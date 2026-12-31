require "test_helper"

# Presence and gates at the command layer (spec/03 §3 and §7, ADR-0003, D-06, D-07): every kind of command × who calls
# it. The rows are written out here, not read from Autonomy::Policy, so a change to the table shows up as a change to
# this one. The concern refuses only what nothing in the request could lift; a cell that waits on evidence or a decider's
# yes (`hard_signal`, `verdict`) passes it, and the model's `track_event` judges (test/models/autonomy/policy_test.rb).
class CommandPresenceTest < ActionDispatch::IntegrationTest
  include CommandFixtures, TestExtension

  setup { let_agents_bring_all(*ASKING) }

  QUOTE = "pode fechar, sim"

  # Who calls: the owner's session, or a token of this presence and these scopes, with a quote or without.
  CALLERS = {
    "the owner" => { owner: true },
    "an agent that only reads" => { scopes: %w[ read ] },
    "an agent that writes" => { scopes: %w[ read write ] },
    "an agent that writes, quoting" => { scopes: %w[ read write ], quote: true },
    "an agent relaying the owner" => { scopes: %w[ read write relay ], quote: true },
    "an agent that may relay, quoting nothing" => { scopes: %w[ read write relay ] },
    "an agent that relays but may not write" => { scopes: %w[ read relay ], quote: true },
    "an unattended run" => { scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  # kind => caller => the voice it spoke with when the request reached the action, or the refusal's code
  ROWS = {
    # A read carries no body, so it has no quote to relay: it is an agent's, and the owner's words ride on writes.
    "read" => {
      "the owner" => "owner", "an agent that only reads" => "agent", "an agent that writes" => "agent",
      "an agent that writes, quoting" => "agent", "an agent relaying the owner" => "agent",
      "an agent that may relay, quoting nothing" => "agent", "an agent that relays but may not write" => "agent",
      "an unattended run" => "unattended"
    },
    "fact" => {
      "the owner" => "owner", "an agent that only reads" => "forbidden_presence", "an agent that writes" => "agent",
      "an agent that writes, quoting" => "agent", "an agent relaying the owner" => "relay",
      "an agent that may relay, quoting nothing" => "agent", "an agent that relays but may not write" => "forbidden_presence",
      "an unattended run" => "unattended"
    },
    "autonomous" => {
      "the owner" => "owner", "an agent that only reads" => "forbidden_presence", "an agent that writes" => "agent",
      "an agent that writes, quoting" => "agent", "an agent relaying the owner" => "relay",
      "an agent that may relay, quoting nothing" => "agent", "an agent that relays but may not write" => "forbidden_presence",
      "an unattended run" => "unattended"
    },
    "owner_act" => {
      "the owner" => "owner", "an agent that only reads" => "forbidden_presence", "an agent that writes" => "agent",
      "an agent that writes, quoting" => "agent", "an agent relaying the owner" => "relay",
      "an agent that may relay, quoting nothing" => "agent", "an agent that relays but may not write" => "forbidden_presence",
      "an unattended run" => "forbidden_presence"
    },
    "door" => {
      "the owner" => "owner", "an agent that only reads" => "forbidden_presence", "an agent that writes" => "gate_required",
      "an agent that writes, quoting" => "gate_required", "an agent relaying the owner" => "relay",
      "an agent that may relay, quoting nothing" => "gate_required", "an agent that relays but may not write" => "forbidden_presence",
      "an unattended run" => "forbidden_presence"
    },
    "approval" => {
      "the owner" => "owner", "an agent that only reads" => "forbidden_presence", "an agent that writes" => "gate_required",
      "an agent that writes, quoting" => "gate_required", "an agent relaying the owner" => "relay",
      "an agent that may relay, quoting nothing" => "gate_required", "an agent that relays but may not write" => "forbidden_presence",
      "an unattended run" => "forbidden_presence"
    }
  }.freeze

  ACTIONS = { "read" => [ :get, "read" ], "fact" => [ :post, "fact" ], "autonomous" => [ :post, "autonomous" ], "owner_act" => [ :post, "owner_act" ],
    "door" => [ :post, "door" ], "approval" => [ :post, "approval" ] }.freeze

  ROWS.each do |kind, callers|
    callers.each do |caller_name, expected|
      test "answers #{expected} to #{caller_name} calling a #{kind} command" do
        draw_command_fixtures do
          call kind, CALLERS.fetch(caller_name)

          if %w[ owner agent relay unattended ].include?(expected)
            assert_response :success
            assert_equal expected, response.parsed_body.dig("data", "voice")
          else
            assert_response Brain::Error.for(expected).status
            assert_equal expected, response.parsed_body.dig("error", "code")
          end
        end
      end
    end
  end

  # An extension's commands (P3-02) are in the same table while it is on: the real route of each kind, no second path.
  EXTENSION_COMMANDS = {
    "read" => [ :get, "/batches/list.json", {} ], "fact" => [ :post, "/batches/bake.json", { title: "Broa", prov: "declarado" } ],
    "owner_act" => [ :post, "/batches/discard.json", { code: "BATCH-0001", prov: "declarado" } ]
  }.freeze

  EXTENSION_COMMANDS.each do |kind, (verb, path, body)|
    ROWS.fetch(kind).each do |caller_name, expected|
      test "answers #{expected} to #{caller_name} calling an extension's #{kind} command, while it is on" do
        turn_on_test_extension
        caller = CALLERS.fetch(caller_name)
        caller = caller.merge(quote: nil) if verb == :get
        before = Batches::Batch.count

        extension_call verb, path, body.merge(caller[:quote] ? { quote: QUOTE } : {}), caller

        if %w[ owner agent relay unattended ].include?(expected)
          assert_response :success
        else
          assert_response Brain::Error.for(expected).status
          assert_equal expected, response.parsed_body.dig("error", "code")
          assert_equal before, Batches::Batch.count
        end
      end
    end
  end

  test "lists the presence rows of an extension's commands in the catalog only while it is on" do
    rows = ->(entries) { entries.select { it.owner == "batches" }.to_h { [ it.name, it.presence ] } }

    assert_empty rows.(Brain::Commands::Catalog.entries)

    turn_on_test_extension
    listed = rows.(Brain::Commands::Catalog.entries)
    assert_equal %w[ batches.bake batches.discard batches.list ], listed.keys
    assert_equal({ "owner" => "allowed", "relay" => "allowed", "agent" => "allowed", "unattended" => "allowed", "phone" => "forbidden_presence" }, listed["batches.list"])
    assert_equal({ "owner" => "allowed", "relay" => "allowed", "agent" => "allowed", "unattended" => "allowed", "phone" => "forbidden_presence" }, listed["batches.bake"])
    assert_equal({ "owner" => "allowed", "relay" => "allowed", "agent" => "gate_required", "unattended" => "forbidden_presence", "phone" => "forbidden_presence" }, listed["batches.discard"])

    turn_off_test_extension
    assert_empty rows.(Brain::Commands::Catalog.entries)
  end

  test "keeps the owner's words only for a token that may relay them (D-06)" do
    draw_command_fixtures do
      call "fact", CALLERS.fetch("an agent relaying the owner")
      assert_equal QUOTE, response.parsed_body.dig("data", "quote")

      call "fact", CALLERS.fetch("an agent that writes, quoting")
      assert_nil response.parsed_body.dig("data", "quote")
      assert_equal "agent", response.parsed_body.dig("data", "presence")
    end
  end

  test "takes the voice from the token and never from the request (L-02)" do
    draw_command_fixtures do
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write ] }) do
        post "/fixtures/fact.json", params: { name: "x", presence: "owner" }.to_json,
          headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json", "X-Brain-Presence" => "owner" }

        assert_response :bad_request
        assert_equal "presence", response.parsed_body.dig("error", "field")

        post "/fixtures/fact.json", params: { name: "x" }.to_json,
          headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json", "X-Brain-Presence" => "owner" }

        assert_equal "agent", response.parsed_body.dig("data", "presence")
      end
    end
  end

  test "judges the declared params of a command with the schema, by type and by list" do
    draw_command_fixtures do
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write ] }) do
        headers = { "Authorization" => "Bearer t", "Content-Type" => "application/json" }

        post "/fixtures/fact.json", params: { name: "x", count: 2, tags: %w[ a b ], day: "2026-12-14", level: "a" }.to_json, headers: headers
        assert_response :success

        [ { count: "dois" }, { tags: "a" }, { day: "amanhã" }, { level: "c" } ].each do |wrong|
          post "/fixtures/fact.json", params: { name: "x" }.merge(wrong).to_json, headers: headers
          assert_response :bad_request, wrong.inspect
          assert_equal wrong.keys.first.to_s, response.parsed_body.dig("error", "field")
        end

        get "/fixtures/read.json?limit=5&archived=true", headers: headers
        assert_response :success

        get "/fixtures/read.json?limit=cinco", headers: headers
        assert_response :bad_request
      end
    end
  end

  test "lets an agent's write through the CSRF check by its token, and a write by a token on an undeclared action meet it" do
    allowed = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    draw_command_fixtures do
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write ] }) do
        post "/fixtures/fact.json", params: { name: "x" }.to_json,
          headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
        assert_response :success

        post "/fixtures/fact", params: { name: "x" }, headers: { "Authorization" => "Bearer t" }
        assert_response :unprocessable_content
      end
    end
  ensure
    ActionController::Base.allow_forgery_protection = allowed
  end

  private
    def extension_call(verb, path, body, caller)
      if caller[:owner]
        get "/dev/session"
        process verb, path, **(verb == :get ? {} : { params: body.to_json, headers: { "Content-Type" => "application/json" } })
      else
        Brain::BearerAuth.with_tokens("t" => { scopes: caller[:scopes], presence: caller[:presence] || "agent" }) do
          process verb, path, params: (body.to_json unless verb == :get),
            headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
        end
      end
    end

    def call(kind, caller)
      verb, action = ACTIONS.fetch(kind)
      body = caller[:quote] ? { name: "x", quote: QUOTE } : { name: "x" }
      body = body.except(:name) unless kind == "fact"

      if caller[:owner]
        get "/dev/session"
        process verb, "/fixtures/#{action}.json", **(verb == :get ? {} : { params: body.to_json, headers: { "Content-Type" => "application/json" } })
      else
        Brain::BearerAuth.with_tokens("t" => { scopes: caller[:scopes], presence: caller[:presence] || "agent" }) do
          process verb, "/fixtures/#{action}.json", params: (body.to_json unless verb == :get),
            headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
        end
      end
    end
end

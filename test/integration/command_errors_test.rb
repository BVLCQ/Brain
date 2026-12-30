require "test_helper"

# F-06 (spec/03 §2): errors come in one shape, `{ok: false, error: {code, message, …}}`, with the code's HTTP status. Each
# code is produced by a request here, and the table below is the spec's, so a code added or moved shows up in the diff.
class CommandErrorsTest < ActionDispatch::IntegrationTest
  include CommandFixtures, DiskFixtures

  WRITE = "token-escrita"
  READ = "token-leitura"

  # code => [HTTP status, CLI exit code, the fields it adds]
  CODES = {
    "usage" => [ 400, 1, %w[ field ] ],
    "ambiguous" => [ 409, 2, %w[ candidates ] ],
    "duplicate_suspected" => [ 409, 2, %w[ candidates ] ],
    "not_found" => [ 404, 3, [] ],
    "validation" => [ 422, 4, %w[ field ] ],
    "forbidden_presence" => [ 403, 4, [] ],
    "gate_required" => [ 403, 4, %w[ review_url review_code ] ],
    "door_closed" => [ 403, 4, [] ],
    "too_many_requests" => [ 429, 9, [] ]
  }.freeze

  test "keeps the spec's table of codes, statuses and exit codes" do
    assert_equal CODES.keys.sort, Brain::Error::CODES.keys.sort
    assert_equal CODES.transform_values { it.first(2) }, Brain::Error::CODES.transform_values { [ it.status, it.exit_code ] }
  end

  CODES.each do |code, (status, _exit, fields)|
    test "answers #{code} with HTTP #{status} in the envelope, with its message and fields" do
      draw_command_fixtures do
        with_tokens { get "/fixtures/refuse/#{code}.json", headers: bearer(READ) }

        assert_response status
        error = response.parsed_body.fetch("error")
        assert_equal false, response.parsed_body["ok"]
        assert_equal [ "ok", "error" ], response.parsed_body.keys
        assert_equal code, error["code"]
        assert_equal I18n.t(code, scope: "brain.errors"), error["message"]
        assert_equal fields.sort, (error.keys - %w[ code message ]).sort
      end
    end
  end

  # The disk's refusals (#109): he is told to repeat only what was not recorded, and to look first when Brain cannot know.
  test "tells what a refusing disk did not record from what may be recorded" do
    refused, maybe = %w[ disk_refused disk_maybe_recorded ].map { I18n.t(it, scope: "brain.errors") }

    with_tokens do
      said = lambda do |hook, error|
        send(hook, Decision, :make) { |*, **| raise error }
        assert_difference(-> { Decision.count }, hook == :just_after ? 1 : 0) do
          post decisions_path(format: :json), params: { title: "Fornada", decided_by: [ "Você" ], prov: "observado", source: "conversa" }.to_json, headers: json_headers(WRITE)
        end
        assert_response :unprocessable_entity
        response.parsed_body.dig("error", "message")
      end

      assert_equal refused, said.(:just_before, Errno::ENOSPC.new)
      assert_equal refused, said.(:just_before, SQLite3::FullException.new("database or disk is full"))
      assert_equal maybe, said.(:just_after, Errno::ENOSPC.new), "its event is there"
      assert_equal maybe, said.(:just_before, SQLite3::IOException.new("disk I/O error")), "SQLite cannot say"
    end
  end

  test "refuses a request the schema does not hold, as usage, naming the field" do
    CommandProbeStore.reset!

    with_tokens do
      post command_probes_path(format: :json), params: { command_probe: { title: "A", progress: 80 } }.to_json, headers: json_headers(WRITE)
      assert_error "usage", 400, field: "progress"

      post command_probes_path(format: :json), params: { command_probe: { note: "sem título" } }.to_json, headers: json_headers(WRITE)
      assert_error "usage", 400, field: "title"

      post command_probes_path(format: :json), params: { command_probe: { title: 3 } }.to_json, headers: json_headers(WRITE)
      assert_error "usage", 400, field: "title"

      post command_probes_path(format: :json), params: { command_probe: "texto" }.to_json, headers: json_headers(WRITE)
      assert_error "usage", 400, field: "command_probe"

      assert_equal 2, CommandProbeStore.list.size
    end
  end

  test "takes the declared params flat, as the CLI sends them, or nested, as a form does" do
    CommandProbeStore.reset!

    with_tokens do
      post command_probes_path(format: :json), params: { title: "Flat" }.to_json, headers: json_headers(WRITE)
      assert_response :created

      post command_probes_path(format: :json), params: { command_probe: { title: "Nested" } }.to_json, headers: json_headers(WRITE)
      assert_response :created
    end
  end

  test "refuses a malformed JSON body as usage" do
    with_tokens do
      post command_probes_path(format: :json), params: "{ not json", headers: json_headers(WRITE)

      assert_error "usage", 400
      assert_equal I18n.t("brain.errors.json_malformed"), response.parsed_body.dig("error", "message")
    end
  end

  test "refuses what the model refuses as validation, with the field" do
    with_tokens do
      post command_probes_path(format: :json), params: { command_probe: { title: "   " } }.to_json, headers: json_headers(WRITE)

      assert_error "validation", 422, field: "title"
      assert_equal I18n.t("command_probes.errors.blank_title"), response.parsed_body.dig("error", "message")
    end
  end

  test "judges what the action will read, so the query cannot carry what the body is refused" do
    draw_command_fixtures do
      with_tokens do
        post "/fixtures/fact.json?level=c&count=abc", params: { name: "x" }.to_json, headers: json_headers(WRITE)
        assert_error "usage", 400, field: "level"

        post "/fixtures/fact.json?progress=1", params: { name: "x" }.to_json, headers: json_headers(WRITE)
        assert_error "usage", 400, field: "progress"

        post "/fixtures/fact.json?name=", params: { name: "x" }.to_json, headers: json_headers(WRITE)
        assert_error "usage", 400, field: "name"

        post "/fixtures/fact.json?format=json", params: { name: "x" }.to_json, headers: { "Authorization" => "Bearer #{WRITE}", "Content-Type" => "application/json" }
        assert_response :success

        get "/fixtures/read.json", headers: json_headers(READ), env: { "RAW_POST_DATA" => { limit: "cinco", junk: 1 }.to_json }
        assert_error "usage", 400

        get "/fixtures/read.json?format=json&limit=3", headers: bearer(READ)
        assert_response :success
      end
    end
  end

  test "judges a scoped command's key alone: nothing beside it, and no second copy of it in the query" do
    CommandProbeStore.reset!

    with_tokens do
      post command_probes_path(format: :json), params: { command_probe: { title: "A" }, progress: 3 }.to_json, headers: json_headers(WRITE)
      assert_error "usage", 400, field: "progress"

      post "#{command_probes_path(format: :json)}?command_probe[progress]=9", params: { command_probe: { title: "A" } }.to_json, headers: json_headers(WRITE)
      assert_error "usage", 400, field: "command_probe"

      post "#{command_probes_path(format: :json)}?progress=1", params: { title: "A" }.to_json, headers: json_headers(WRITE)
      assert_error "usage", 400, field: "progress"

      post command_probes_path(format: :json), params: { title: "A", command_probe: { title: "A", progress: 3 } }.to_json, headers: json_headers(WRITE)
      assert_error "usage", 400, field: "title"

      assert_equal 2, CommandProbeStore.list.size
    end
  end

  test "hands a flat body to the action under its scope key" do
    CommandProbeStore.reset!

    with_tokens do
      post command_probes_path(format: :json), params: { title: "Flat", note: "n" }.to_json, headers: json_headers(WRITE)

      assert_response :created
      assert_equal "Flat", CommandProbeStore.list.last[:title]
    end
  end

  test "refuses an array or null body with the message for params that are not an object, never naming _json" do
    draw_command_fixtures do
      with_tokens do
        [ [ 1, 2 ].to_json, "null", "3" ].each do |body|
          post "/fixtures/fact.json", params: body, headers: json_headers(WRITE)

          assert_error "usage", 400
          assert_equal I18n.t("brain.errors.params_object"), response.parsed_body.dig("error", "message")
          assert_nil response.parsed_body.dig("error", "field")
        end
      end
    end
  end

  test "words an enum, a date and a length miss for what they are" do
    draw_command_fixtures do
      with_tokens do
        post "/fixtures/fact.json", params: { name: "x", level: "c" }.to_json, headers: json_headers(WRITE)
        assert_error "usage", 400, field: "level"
        assert_equal I18n.t("brain.errors.param_enum", field: "level", values: "a ou b"), response.parsed_body.dig("error", "message")

        post "/fixtures/fact.json", params: { name: "x", day: "amanhã" }.to_json, headers: json_headers(WRITE)
        assert_error "usage", 400, field: "day"
        assert_equal I18n.t("brain.errors.param_date", field: "day"), response.parsed_body.dig("error", "message")

        post "/fixtures/fact.json", params: { name: "é" * 10_001 }.to_json, headers: json_headers(WRITE)
        assert_error "usage", 400, field: "name"
        assert_equal I18n.t("brain.errors.param_too_long", field: "name", max: 10_000), response.parsed_body.dig("error", "message")

        post "/fixtures/fact.json", params: { name: "é" * 10_000 }.to_json, headers: json_headers(WRITE)
        assert_response :success
      end
    end
  end

  test "refuses a 2 MB title before it reaches the action" do
    CommandProbeStore.reset!

    with_tokens do
      post command_probes_path(format: :json), params: { title: "A" * 2_000_000 }.to_json, headers: json_headers(WRITE)

      assert_error "usage", 400, field: "title"
      assert_equal 2, CommandProbeStore.list.size
    end
  end

  test "lets a bearer token decide who speaks, and ignores the owner's cookie beside it" do
    draw_command_fixtures do
      get "/dev/session"

      with_tokens do
        post "/fixtures/door.json", params: {}.to_json, headers: json_headers(READ)
        assert_error "forbidden_presence", 403

        post "/fixtures/door.json", params: {}.to_json, headers: json_headers(WRITE)
        assert_error "gate_required", 403

        post "/fixtures/fact.json", params: { name: "x" }.to_json, headers: json_headers(WRITE)
        assert_equal "agent", response.parsed_body.dig("data", "presence")

        post "/fixtures/fact.json", params: { name: "x" }.to_json, headers: json_headers("token-que-nao-existe")
        assert_response :unauthorized

        post "/fixtures/fact.json", params: { name: "x" }.to_json, headers: { "Content-Type" => "application/json" }
        assert_equal "owner", response.parsed_body.dig("data", "presence")
      end
    end
  end

  test "skips the CSRF check only when the token gave the presence" do
    allowed = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    draw_command_fixtures do
      get "/dev/session"

      with_tokens do
        post "/fixtures/fact.json", params: { name: "x" }.to_json, headers: json_headers(WRITE)
        assert_response :success
        assert_equal "agent", response.parsed_body.dig("data", "presence")

        post "/fixtures/fact.json", params: { name: "x" }.to_json, headers: json_headers("token-que-nao-existe")
        assert_response :unprocessable_entity

        post "/fixtures/fact.json", params: { name: "x" }.to_json, headers: { "Content-Type" => "application/json" }
        assert_response :unprocessable_entity
      end
    end
  ensure
    ActionController::Base.allow_forgery_protection = allowed
  end

  test "maps what Rails raises to the same codes" do
    draw_command_fixtures do
      with_tokens do
        get "/fixtures/refuse/record_not_found.json", headers: bearer(READ)
        assert_error "not_found", 404

        get "/fixtures/refuse/param_missing.json", headers: bearer(READ)
        assert_error "usage", 400, field: "thing"

        get "/fixtures/refuse/record_invalid.json", headers: bearer(READ)
        assert_error "validation", 422, field: "slug"
      end
    end
  end

  test "refuses a token the action does not open itself to as forbidden_presence, a read with no token as unauthorized" do
    with_tokens do
      get people_path(format: :json), headers: bearer(WRITE)
      assert_error "forbidden_presence", 403

      get people_path(format: :json)
      assert_response :unauthorized
      assert_equal %w[ ok error ], response.parsed_body.keys
      assert_equal "unauthorized", response.parsed_body.dig("error", "code")

      get people_path(format: :json), headers: bearer("outro-token")
      assert_response :unauthorized
    end
  end

  test "refuses a read token a change as forbidden_presence, and a gated change by an agent alone as gate_required" do
    draw_command_fixtures do
      with_tokens do
        post "/fixtures/fact.json", params: { name: "x" }.to_json, headers: json_headers(READ)
        assert_error "forbidden_presence", 403
        assert_equal I18n.t("brain.errors.scope_required", needed: "write"), response.parsed_body.dig("error", "message")

        post "/fixtures/door.json", params: {}.to_json, headers: json_headers(WRITE)
        assert_error "gate_required", 403
      end
    end
  end

  # What Rails does with an error it knows is a page of its status, and with any other one a 500: a refusal is never a fault.
  test "answers a refusal on the HTML face with the page of its status, in words, never the one of a fault" do
    pages = { "usage" => 400, "not_found" => 404, "record_not_found" => 404, "param_missing" => 400, "record_invalid" => 422 }
    pages.reverse_merge!(Brain::Error::CODES.keys.index_with(422))

    draw_command_fixtures do
      get "/dev/session"

      pages.each do |code, status|
        as_in_production { get "/fixtures/refuse/#{code}" }
        assert_equal [ status, Rails.root.join("public/#{status}.html").read ], [ response.status, response.body ], code
      end
    end
  end

  # Rails looks at an error's cause for who answers it, so each of these came to the refusal's page as the refusal it hides.
  test "answers a fault with the page of a fault, and reports it, though there is a refusal in it" do
    draw_command_fixtures do
      get "/dev/session"

      { "in_a_view" => "Brain::Error::NotFound", "while_rescuing" => "ArgumentError" }.each do |fault, reported|
        report = assert_error_reported(reported.constantize) { as_in_production { get "/fixtures/fault/#{fault}" } }
        assert_equal [ 500, Rails.root.join("public/500.html").read ], [ response.status, response.body ], fault
        assert_not report.handled?, fault
      end
      assert_no_error_reported { as_in_production { get "/fixtures/refuse/not_found" } }
    end
  end

  # An agent told "não encontrado" goes looking for a record, where Brain is what broke.
  test "answers a fault on the JSON face as a fault, and reports it, though there is a refusal in it" do
    faults = { "in_a_view" => "Brain::Error::NotFound", "in_a_view_on_a_full_disk" => "Brain::Error::DiskRefused", "after_the_answer" => "Brain::Error::NotFound",
      "while_rescuing" => "ArgumentError", "hiding_a_missing_record" => "ArgumentError" }

    draw_command_fixtures do
      get "/dev/session"

      faults.each do |fault, reported|
        report = assert_error_reported(reported.constantize) { as_in_production { get "/fixtures/fault/#{fault}.json" } }
        assert_response :internal_server_error, fault
        assert_nil response.parsed_body["ok"], fault
        assert_not report.handled?, fault
      end
      assert_no_error_reported { as_in_production { get "/fixtures/refuse/not_found.json" } }
      assert_error "not_found", 404
    end
  end

  private
    # Where an error has its page, and no page tells its details.
    def as_in_production
      config = Rails.application.env_config
      was = config.slice("action_dispatch.show_detailed_exceptions", "action_dispatch.show_exceptions")
      config.merge!("action_dispatch.show_detailed_exceptions" => false, "action_dispatch.show_exceptions" => :all)
      yield
    ensure
      config.merge!(was)
    end

    def with_tokens(&)
      Brain::BearerAuth.with_tokens(
        WRITE => { client_id: "agent", scopes: %w[ read write ] },
        READ => { client_id: "agent", scopes: %w[ read ] }, &
      )
    end

    def bearer(token)
      { "Authorization" => "Bearer #{token}" }
    end

    def json_headers(token)
      bearer(token).merge("Content-Type" => "application/json", "Accept" => "application/json")
    end

    def assert_error(code, status, field: nil)
      assert_response status
      assert_equal code, response.parsed_body.dig("error", "code")
      assert_equal field, response.parsed_body.dig("error", "field") if field
    end
end

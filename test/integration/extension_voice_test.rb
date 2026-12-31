require "test_helper"

# Whose an extension's event is (Event#by_owner?, the review of #70 part a): what the owner does to a record of an extension, by
# its command, is his, and so is a relay's with his words; an agent's alone is not. Said through the commands themselves, on the
# JSON face and by MCP, since calling the model as the owner was what hid the fault.
class ExtensionVoiceTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper

  setup :let_agents_bring_all

  # The owner, an agent alone and an unattended run, each with a value of its own, then a relay, whose words may put back
  # what the owner replaced. `/mcp` speaks only to a token (spec/03 §5), so it has no voice of the owner's own. A rename is
  # not here: it declares no opposite yet, which part b gives it.
  VOICE_OF = { owner: "owner", agent: "agent", unattended: "unattended", relay: "relay" }.freeze
  HIS = %i[ owner relay ].freeze

  # [ the record, the face, how the command is called, the param it changes, another value for it, the field read back ]
  CALLS = {
    "an opportunity's edit" => [ -> { opportunities_opportunities(:encomendas) }, :json, [ :patch, "/opportunities/update", { code: "OPP-0091" } ], :problem, "Os pedidos se perdem", :problem ],
    "a process's edit, by MCP" => [ -> { processes_processes(:caixa) }, :mcp, [ "brain_processes", { action: "update", params: { code: "PROC-0092" } } ], :io, "Da caixa para a gaveta", :io ],
    "a process's edit" => [ -> { processes_processes(:levain) }, :json, [ :patch, "/processes/update", { code: "PROC-0091" } ], :per_month, 21, :per_month ]
  }.freeze

  # The owner speaks from his own session (no token); the others from a token each one really holds.
  setup do
    acting_as(:owner) { %w[ opportunities processes ].each { Extension.turn_on(it) } }
    @tokens = { unattended: run_token, relay: relay_token, agent: agent_token }
  end

  CALLS.each do |name, (find, face, how, param, another, field)|
    test "counts #{name} as the owner's when he or a relay does it, and as an agent's when an agent or an unattended run does" do
      record = instance_exec(&find)
      was = record.public_send(field)

      # Each voice writes a value of its own: one of his, once written, is not for an agent to put back.
      VOICE_OF.except(:owner).then { |voices| face == :mcp ? voices : VOICE_OF }.each_with_index do |(who, voice), turn|
        reset!
        get dev_session_path if who == :owner
        value = param == :per_month ? 20 + turn : "#{another} #{who} #{turn}"
        say(face, @tokens[who], how, { param => value }, quote: who == :relay)
        assert_response :success, "#{who}: #{response.body}"

        event = record.events.order(:id).last
        assert_equal [ "extension", HIS.include?(who), voice ], [ event.actor_kind, event.by_owner?, event.particulars["voice"] ], who.to_s
      end
    end

    test "keeps #{name}, when it is the owner's or a relay's, from an agent alone and an unattended run, by undo and by the command" do
      record = instance_exec(&find)
      # A value stands from before any event, and a relay with his words replaces it: putting the old one back is taking
      # his word back. (On MCP the relay stands for him: it speaks only to a token.)
      record.update_column(field, another.is_a?(Numeric) ? another - 1 : "#{another} de antes")
      was = record.reload.public_send(field)
      back = was.is_a?(Numeric) ? was.to_i : was
      face == :mcp or get dev_session_path
      say(face, @tokens[:relay], how, { param => another }, quote: true)
      assert_response :success, response.body
      his = record.events.order(:id).last

      %i[ agent unattended ].each do |alone|
        [ [ :json, [ :post, "/eventos/#{his.id}/desfazer", {} ], {} ], [ face, how, { param => back } ] ].each do |way, call, params|
          assert_no_difference -> { record.events.count }, "#{alone} by #{call[0..1].join(" ")}" do
            say(way, @tokens[alone], call, params, quote: false)
            assert_includes %w[ gate_required forbidden_presence ], error_code, "#{alone}: #{response.body}"
          end
        end
      end
      acting_as(:relay) { his.reload.undo }
      assert_equal was, record.reload.public_send(field)
    end
  end

  private
    def run_token = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }.token
    def relay_token = acting_as(:owner) { AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read write relay ]) }.token
    def agent_token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }.token

    def acting_as(who, &)
      Current.set(**ActiveSupport::TestCase::PRESENCE_CASES.fetch(who), &)
    end

    def say(face, token, how, params, quote:)
      @result = nil
      quote = quote ? { quote: "ok" } : {}

      if face == :mcp
        tool, given = how
        mcp_initialize(token: token)
        @result, = mcp_call(tool, { action: given[:action], params: given[:params].merge(prov: "observado", source: "SRC-0001").merge(params), **quote }, token: token)
      else
        verb, path, given = how
        headers = { "Content-Type" => "application/json" }.tap { it["Authorization"] = "Bearer #{token}" if token }
        process verb, "#{path}.json", params: { prov: "observado", source: "SRC-0001", **given, **params, **quote }.to_json, headers:
      end
    end

    def error_code = (@result&.dig("error", "code") || response.parsed_body&.dig("error", "code"))
end

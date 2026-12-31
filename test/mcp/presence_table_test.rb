require "test_helper"
require_relative "../integration/token_presence_test"

# The presence table by MCP (spec/03 §7, D-06, D-07, ADR-0003): every kind of command × every token, called as a tool,
# answers the voice or the refusal the JSON face answers (TokenPresenceTest::ROWS, the one copy of the table), with
# `via: mcp`. The Core's commands are all reads and facts today, so the test's own controller stands in for the owner
# acts, doors and approvals: a tool group of its commands, dispatched through the same path every Core group takes.
class McpPresenceTableTest < ActionDispatch::IntegrationTest
  include McpCalls, CommandFixtures

  setup { let_agents_bring_all(*ASKING) }

  QUOTE = TokenPresenceTest::QUOTE
  PATHS = { "read" => [ "GET", "/fixtures/read", "read_it" ] }.merge(
    %w[ fact autonomous owner_act door approval ].to_h { [ it, [ "POST", "/fixtures/#{it}", it ] ] }
  ).freeze

  TokenPresenceTest::ROWS.each do |kind, callers|
    callers.except("the owner").each do |caller_name, expected|
      test "answers #{expected} to #{caller_name} calling a #{kind} tool action" do
        caller = TokenPresenceTest::CALLERS.fetch(caller_name)
        access = access_for(caller)

        draw_command_fixtures do
          arguments = { action: kind, params: (kind == "fact" ? { name: "x" } : {}) }
          arguments[:quote] = QUOTE if caller[:quote] && kind != "read"
          body = JSON.parse(fixtures_group.call(access, arguments).content.first[:text])

          if expected.in?(Autonomy::Policy::VOICES)
            assert_equal true, body["ok"], body.inspect
            assert_equal [ expected, "mcp", (QUOTE if expected == "relay") ], body["data"].values_at("voice", "via", "quote")
          else
            assert_equal expected, body.dig("error", "code"), body.inspect
          end
        end
      end
    end
  end

  test "lists for each token the fixture actions its voice is not refused outright" do
    draw_command_fixtures do
      visible = ->(caller) { fixtures_group.visible(access_for(caller)).keys.sort }

      assert_equal %w[ read ], visible.(scopes: %w[ read ])
      assert_equal %w[ autonomous fact owner_act read ], visible.(scopes: %w[ read write ])
      assert_equal %w[ approval autonomous door fact owner_act read ], visible.(scopes: %w[ read write relay ])
      assert_equal %w[ autonomous fact read ], visible.(run: true)
    end
  end

  private
    def fixtures_group
      entries = PATHS.map do |kind, (verb, path, action)|
        Brain::Commands::Catalog::Entry.new(declaration: CommandFixturesController.command_declarations.fetch(action).with(name: "fixtures.#{kind}"), verb:, path:)
      end
      BrainMcp::Group.new("brain_fixtures", entries)
    end

    def access_for(caller)
      access_token = if caller[:run]
        acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }
      else
        acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: caller[:scopes]) }
      end
      BrainMcp::Access.from(Brain::BearerAuth.verify(access_token.token))
    end
end

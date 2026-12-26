require "test_helper"

# What the setup knows of his agent's Google connector (P8-04d): Conexões' own probe, read. It calls nothing.
class Setup::ConnectorCheckTest < ActiveSupport::TestCase
  include ConnectedAgent

  setup do
    Harness.delete_all
    turn_on "google"
  end

  test "finds a kind only when every tool that reads it is in the last answer" do
    connect_agent
    tools = Source::Kind.find("gmail").tools_for("claude-code")
    assert_operator tools.size, :>, 1
    answered tools
    assert_equal({ "gmail" => true, "gcal" => false, "drive" => false }, findings)
    answered tools.drop(1)
    assert_equal false, findings["gmail"]

    Connections::Probe.create!(connection: "google", status: "falhou", message: "O agente não respondeu a tempo.")
    assert_equal tools.drop(1), check.answer.tool_names, "a check that failed takes no answer away"
  end

  test "says why no agent can answer, and finds nothing of one that did not" do
    assert_match(/nenhum agente conectado/, check.unavailable)
    connect_agent "hermes"
    assert_match(/Hermes/, check.unavailable)
    answered Source::Kind.find("gmail").tools_for("claude-code")
    assert_empty findings

    connect_agent
    assert_nil check.unavailable, "one that can, though it came second"
  end

  test "shows the last job while it has something to say" do
    assert_nil check.run
    connect_agent
    run = acting_as(:owner) { Connections::Kinds.start_probe }
    assert_equal [ run, true ], [ check.run, check.busy? ]
    acting_as(:owner) { run.cancel }
    assert_equal run, check.run
    run.update_columns(status: "concluido")
    assert_nil check.run
  end

  private
    def check = Setup::ConnectorCheck.new
    def answered(names) = Connections::Probe.create!(connection: "google", status: "ok", tools: names.map { { "name" => it, "inputs" => [] } })
    def findings = check.findings(Setup::SourceChoices.kinds).to_h { |kind, found| [ kind.key, found ] }
end

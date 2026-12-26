require "test_helper"

# Conectar pressed on a page older than the agent's uninstall (#384), from Agentes and from Seu agente: he is told, in words
# with no path, where he pressed, and nothing is written. In a fake home, never this computer's.
class AgentUninstalledTest < ActionDispatch::IntegrationTest
  setup do
    @harness_machine.install_cli
    host! "127.0.0.1:3000"
    get dev_session_path
  end

  test "says the agent is gone where he pressed Conectar, and starts nothing" do
    before = @harness_machine.tree
    step = Setup.new.find("agente").path

    { nil => settings_agents_path(agente: "codex"), step => "#{step}?agente=codex" }.each do |return_to, back|
      post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" }, return_to: }.compact

      assert_redirected_to back
      assert_equal I18n.t("harnesses.refusals.agent_gone"), flash[:alert]
      follow_redirect!
      assert_response :success
      assert_no_match(/\.codex/, flash[:alert])
    end
    assert_equal before, @harness_machine.tree
    assert_empty Run.where(kind: Harness::Connectable::RUN_KINDS)
  end
end

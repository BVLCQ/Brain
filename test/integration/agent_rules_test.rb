require "test_helper"

# What an agent may do outside Brain, on its page in Agentes (#138): each rule in the words he gave it with, where it came
# from, and Tirar, which any presence may ask for over JSON and MCP too.
class AgentRulesTest < ActionDispatch::IntegrationTest
  include McpCalls

  RULE = "Bash(git:*)"
  WORDS = "todo comando git, não só o que foi negado, inclusive git push (regra “Bash(git:*)”)"

  setup do
    @harness_machine.install("claude-code")
    @harness = harnesses(:claude_code)
    @question = Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Bash", detail: "git status --short") ], run: runs(:resumed_agent)).sole
    acting_as(:owner) { @question.respond(answer: "liberar sempre") }
    host! "127.0.0.1:3000"
  end

  test "lists each rule on the agent's page, with its question and its key, and takes it back" do
    get dev_session_path
    @harness.rules_file.add("Read")

    get settings_agents_path(agente: "claude-code")
    assert_select "[data-agent-rule]", count: 2
    assert_select "[data-agent-rule='#{RULE}']" do
      assert_select "p", text: WORDS
      assert_select "a[href=?]", question_path(@question), text: @question.code
      assert_select "button[data-command=agent-rule-withdraw][data-row-key=r]", text: "Tirar"
    end
    assert_select "[data-agent-rule=Read]", text: /O Brain não sabe de onde veio/
    assert_select "[data-agent-rules]", text: /uma que já começou termina com o que tinha ao começar/
    assert_select "[data-agent-rules]", text: /Conectar começa sem nada disto/, count: 0
    assert_select "form[data-turbo-confirm*='tira tudo o que você liberou']"

    delete settings_agent_rule_path("claude-code"), params: { rule: RULE }
    assert_redirected_to settings_agents_path(agente: "claude-code")
    assert_match(/\ATirado: o Claude Code não tem mais essa permissão\. Uma execução que já começou termina/, flash[:notice])
    assert_equal [ "Read" ], @harness.allow_rules

    delete settings_agent_rule_path("claude-code"), params: { rule: "Read" }
    get settings_agents_path(agente: "claude-code")
    assert_select "[data-agent-rules]", text: /Nada liberado fora do Brain/
    get activity_path
    assert_match "irou o que estava liberado para Claude Code: #{RULE}", CGI.unescapeHTML(response.body)
  end

  test "shows nothing for an agent not connected that holds none, and what one still holds" do
    get dev_session_path
    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-rules]", count: 0

    @harness.update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    get settings_agents_path(agente: "claude-code")
    assert_select "[data-agent-rule='#{RULE}'] button", text: "Tirar"
    assert_select "[data-agent-rules]", text: /Conectar começa sem nada disto/
  end

  test "says it could not read the file, rather than that there is none" do
    path = @harness.rules_file.path
    File.rename(path, "#{path}.real")
    File.symlink("#{path}.real", path)
    get dev_session_path

    get settings_agents_path(agente: "claude-code")
    assert_response :success
    assert_select "[data-agent-rules-unread]", text: /não conseguiu ler/
    delete settings_agent_rule_path("claude-code"), params: { rule: RULE }
    assert_response :see_other
    assert_predicate flash[:alert], :present?
  end

  test "breaks nothing else when an agent's rules file cannot be read: its question, its answer, and every agent's settings" do
    acting_as(:agent) { @question.apply(how: "segui", prov: "observado", source: "SRC-0901") }
    other = questions(:github_issue)
    path = @harness.rules_file.path
    File.rename(path, "#{path}.real")
    File.symlink("#{path}.real", path)
    get dev_session_path

    get question_path(@question)
    assert_response :success
    assert_select "[data-rule-unread]", text: /O Brain não conseguiu ler o que o Claude Code tem liberado/

    post question_answer_path(other), params: { answer: "não liberar" }, headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_response :unprocessable_content
    acting_as(:owner) { @question.update_columns(status: "respondida") }
    delete question_answer_path(@question), params: { reason: "me enganei" }
    assert_response :see_other
    assert_predicate flash[:alert], :present?

    body, error = mcp_call("brain_settings", { action: "show", params: {} }, token: mcp_token(:write)).then { it }
    assert_not error, body.inspect
    claude = body.dig("data", "agents").find { it["agent"] == "claude-code" }
    assert_nil claude["rules"]
    assert_match(/não conseguiu ler/, claude["rules_note"])
  end

  test "says on the page and in the gate of Responder e retomar that an answer that came back lets the agent do nothing" do
    acting_as(:owner) { @question.retract_answer(reason: "me enganei") }
    acting_as(:owner) { @question.events.find_by!(action: "question_answer_retracted").undo }
    gone = "Esta resposta não libera mais nada: a permissão que ela deu foi tirada. O que o Claude Code tem liberado está em Configurações › Agentes."
    get dev_session_path

    get question_path(@question)
    assert_select "[data-rule-gone]", text: /\A#{Regexp.escape(gone)}/ do
      assert_select "a[href=?]", settings_agents_path(agente: "claude-code"), text: "Ver em Agentes"
    end
    assert_includes acting_as(:owner) { @question.reload.resumption }.lines.map(&:to_s), gone
    acting_as(:owner) { @question.retract_answer(reason: "de novo") && @question.respond(answer: "liberar sempre") }
    assert_not_includes acting_as(:owner) { @question.resumption }.lines.map(&:to_s), gone
  end

  test "points to Liberado sempre, never to a Desconectar that is not there, when only the rules stay" do
    path = @harness.rules_file.path
    File.rename(path, "#{path}.real")
    File.symlink("#{path}.real", path)
    get dev_session_path

    delete settings_agent_connection_path("claude-code")
    assert_match(/tire em Liberado sempre, nesta tela\.\z/, flash[:alert])
    assert_no_match(/desconecte de novo/, flash[:alert])
    follow_redirect!
    assert_select "[data-command=agent-disconnect]", count: 0
  end

  test "lets an agent alone read what each agent holds and take it back, with its source, never give it" do
    token = mcp_token(:write)
    agents = mcp_call("brain_settings", { action: "show", params: {} }, token:).first.dig("data", "agents")
    assert_equal({ "rule" => RULE, "allows" => WORDS, "question" => @question.code, "granted_on" => Current.today.iso8601 }, agents.find { it["agent"] == "claude-code" }["rules"].sole)

    body, error = mcp_call("brain_settings", { action: "rule_withdraw", params: { agent: "claude-code", rule: RULE } }, token:)
    assert error, body.inspect
    assert_equal [ RULE ], @harness.allow_rules, "an agent says where its act came from"
    body, error = mcp_call("brain_settings", { action: "rule_withdraw", params: { agent: "claude-code", rule: RULE, prov: "observado", source: "SRC-0901" } }, token:)
    assert_not error, body.inspect
    assert_equal({ "agent" => "claude-code", "withdrawn" => true, "rules" => [] }, body["data"])

    event = @harness.events.find_by!(action: "harness_rules_withdrawn")
    acting_as(:owner) { assert_raises(Brain::Error) { event.undo } }
    assert_empty @harness.allow_rules
  end

  test "says on the question, once applied, that it still allows, and where to take it back" do
    get dev_session_path
    get question_path(@question)
    assert_select "[data-rule-in-force]", count: 0
    assert_select "[data-command=answer-retract]", count: 1

    acting_as(:agent) { @question.apply(how: "segui", prov: "observado", source: "SRC-0901") }
    get question_path(@question)
    assert_select "[data-command=answer-retract]", count: 0
    assert_select "[data-rule-in-force]", text: /Esta resposta continua liberando: todo comando git/ do
      assert_select "a[href=?]", settings_agents_path(agente: "claude-code"), text: "Tirar em Agentes"
    end

    acting_as(:owner) { @harness.withdraw_rule(RULE) }
    get question_path(@question)
    assert_select "[data-rule-in-force]", count: 0
  end
end

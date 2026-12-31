require "application_system_test_case"

# Configurações › Agentes in a real browser, as the owner's pick C (F-09, U4, spec/07 §6, P4-08c): the list highlights
# the agent found on this machine, Conectar runs as a live job on the detail without a reload, the owner may leave while
# it runs, Testar agora and Desconectar act on the connected agent, "Outro agente…" gives the address and a token once.
# The home is a fake one (FakeHarnessMachine); the agents' presences other than the owner's are refused at the HTTP
# layer (test/integration/agent_connections_test.rb), so the browser is the owner's.
class AgentConnectionsSystemTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    @harness_machine.install_cli.install("codex")
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "connects an agent with its key, follows the job live, tests it and disconnects it after asking" do
    visit settings_agents_path(agente: "codex")
    assert_selector "li#agent_codex[data-state=detected]", text: "encontrado · conectar"
    assert_checked_field "Retransmitir o que você aprova"
    assert_no_checked_field "Escrita"
    assert_no_axe_violations

    find("main h1").click
    send_keys "o"
    assert_selector "#toasts", text: "Conectando o Codex: você pode sair desta tela."
    run = Run.find_by!(kind: "harness_connect")
    assert_selector "[data-agent-detail=codex] #run_#{run.id} [role=status]", text: "na fila"
    mark_the_page

    perform_enqueued_jobs

    within "[data-agent-detail=codex]" do
      assert_selector "#run_#{run.id} [role=status]", text: "concluído"
      assert_selector "#run_#{run.id} li.step-success", count: 6
      assert_selector "[data-agent-status]", text: "conectado · testado em"
      assert_button "Testar agora"
    end
    assert_selector "li#agent_codex[data-state=connected]"
    assert_same_page
    assert_no_axe_violations

    send_keys "p"
    assert_selector "#toasts", text: "Testando o Codex pelo registro dele."
    perform_enqueued_jobs
    assert_selector "[data-agent-detail=codex] [role=status]", text: "concluído"
    assert Run.find_by!(kind: "harness_test").succeeded?

    find("[data-scope=write] button[role=switch][aria-checked=false]").click
    assert_selector "#toasts", text: "Escopos do Codex trocados"
    assert_selector "[data-scope=write] button[role=switch][aria-checked=true]"
    assert_equal %w[ read relay write ], Harness.find_by!(slug: "codex").access_tokens.active.sole.scopes

    accept_confirm(/Desconectar o Codex\?/) { click_button "Desconectar" }
    assert_selector "#toasts", text: "Codex desconectado"
    assert_selector "[data-agent-detail=codex][data-state=detected]"
    assert_no_selector "#run_#{run.id}"
    assert_not Harness.find_by!(slug: "codex").connected?
  end

  test "shows the step that stopped in plain words, and Tentar de novo takes the job to ✓" do
    @harness_machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    visit settings_agents_path(agente: "codex")
    click_button "Conectar"
    assert_selector "[data-agent-detail=codex][data-state=running]"
    run = Run.find_by!(kind: "harness_connect")
    perform_enqueued_jobs

    within "[data-agent-detail=codex]" do
      assert_selector "#run_#{run.id} li.step-error[data-step=test] [data-step-message]", text: "O servidor do Brain no registro do agente não respondeu a tempo."
      assert_selector "[data-agent-status]", text: "o último trabalho dele parou num erro"
    end
    assert_selector "li#agent_codex[data-state=failed]"
    assert_no_axe_violations

    @harness_machine.answer = ->(_call) { FakeHarnessMachine::ANSWERED }
    click_button "Tentar de novo"
    assert_selector "#run_#{run.id} [role=status]", text: "na fila"
    perform_enqueued_jobs
    assert_selector "#run_#{run.id} [role=status]", text: "concluído"
    assert_selector "[data-agent-detail=codex][data-state=connected]"
  end

  test "saves an agent's own config folder, and refuses one that is not there in plain words" do
    FileUtils.mkdir_p(File.join(@harness_machine.root, "codex-trabalho"))
    visit settings_agents_path(agente: "codex")

    fill_in "Pasta de config própria (opcional)", with: "~/nao-existe"
    click_button "Salvar"
    assert_selector "#toasts", text: "Essa pasta não existe."

    fill_in "Pasta de config própria (opcional)", with: "~/codex-trabalho"
    click_button "Salvar"
    assert_selector "#toasts", text: "Pasta de config do Codex salva."
    assert_field "Pasta de config própria (opcional)", with: File.join(@harness_machine.root, "codex-trabalho")
  end

  test "gives another agent the address and a token made for it, shown once in its card" do
    visit settings_agents_path
    click_link "Outro agente…"

    within "[data-agent-detail=outro]" do
      assert_field "Servidor MCP", with: "#{Capybara.current_session.server.base_url}/mcp", readonly: true
      fill_in "Nome do agente", with: "Agente do notebook"
      click_button "Criar um token para ele"
      within("[data-issued-token='Agente do notebook']") { assert_selector "input[type=password]" }
    end
    assert_selector "tr[data-access-token='Agente do notebook']"
    assert_no_axe_violations
  end

  # A Claude Code connected before Conectar installed hooks (P5-06), as the fixtures' stands: Agentes says it has none
  # yet and how to get it, and Desconectar then Conectar installs it, which clears Saúde's drift.
  test "says a Claude Code connected before the hook has none, and Desconectar then Conectar installs it" do
    @harness_machine.install("claude-code")
    visit settings_agents_path(agente: "claude-code")
    within "[data-agent-detail=claude-code][data-state=connected]" do
      assert_selector "[data-agent-hook=missing]", text: /conectado antes de o Brain instalar o lembrete automático, e ainda não o tem\. Desconectar e depois Conectar o instalam/
      assert_no_selector "button[data-command=agent-connect]"
      assert_button "Desconectar"
    end
    assert_includes Harness.find_by!(slug: "claude-code").drift, :hook_missing
    assert_no_axe_violations

    accept_confirm(/Desconectar o Claude Code\?/) { click_button "Desconectar" }
    assert_selector "[data-agent-detail=claude-code][data-state=detected]"
    # An agent not connected has no hook to miss.
    assert_no_selector "[data-agent-hook=missing]"

    # The disconnect streams its refresh of the page (#45): the header's node is one the morph
    # replaces — settle before focusing the page to press its key (#40).
    assert_page_settled
    find("main h1").click
    send_keys "o"
    assert_selector "#toasts", text: "Conectando o Claude Code: você pode sair desta tela."
    perform_enqueued_jobs
    within "[data-agent-detail=claude-code][data-state=connected]" do
      assert_selector "[data-agent-status]", text: "conectado · testado em"
      assert_text "Ao conectar, o Brain instala o lembrete automático"
      assert_no_selector "[data-agent-hook=missing]"
    end
    harness = Harness.find_by!(slug: "claude-code")
    assert harness.hook_installed?, "Conectar again installed the hook and recorded it"
    assert_equal [], harness.drift, "Saúde reads it back as Conectar left it"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on each agent's detail in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      %w[ claude-code codex cursor outro ].each do |agent|
        visit settings_agents_path(agente: agent)
        assert_selector "[data-agent-detail=#{agent}]"
        assert_no_axe_violations
      end
    end
  end

  test "takes back what he let an agent do with its key, on the rule the keys are on" do
    @harness_machine.install("claude-code")
    harnesses(:claude_code).rules_file.write(%w[ Read Bash(git:*) mcp__github__get_issue ])
    visit settings_agents_path(agente: "claude-code")
    assert_selector "[data-agent-rule]", count: 3
    assert_selector "[data-agent-rule] button[aria-keyshortcuts=r]", count: 1
    assert_no_axe_violations

    find("main h1").click
    send_keys "r"
    assert_selector "#toasts", text: "Tirado: o Claude Code não tem mais essa permissão."
    assert_selector "[data-agent-rule]", count: 2

    find("[data-agent-rule='Bash(git:*)'] button").send_keys "j"
    assert_selector "[data-agent-rule=mcp__github__get_issue][data-selected] button[aria-keyshortcuts=r]"
    send_keys "r"
    assert_no_selector "[data-agent-rule=mcp__github__get_issue]"
    assert_equal [ "Bash(git:*)" ], harnesses(:claude_code).allow_rules
  end

  private
    # A reload would wipe this; a morph keeps it.
    def mark_the_page
      page.execute_script("window.livePage = 'the same page'")
    end

    def assert_same_page
      assert_equal "the same page", page.evaluate_script("window.livePage"), "the page was not reloaded"
    end
end

# On a phone (E-21): the list above the detail, Conectar by touch, and no keys on the screen.
class AgentConnectionsMobileTest < MobileSystemTestCase
  include ActiveJob::TestHelper

  setup do
    @harness_machine.install_cli.install("codex")
    reduce_motion
    visit dev_session_path
  end

  test "connects an agent by touch, with no keys on the screen" do
    visit settings_agents_path(agente: "codex")
    assert_no_selector "kbd", visible: true
    assert_no_axe_violations

    click_button "Conectar"
    assert_selector "[data-agent-detail=codex][data-state=running]"
    run = Run.find_by!(kind: "harness_connect")
    perform_enqueued_jobs

    assert_selector "#run_#{run.id} [role=status]", text: "concluído"
    assert_selector "[data-agent-detail=codex][data-state=connected]"
  end

  test "keeps a very long rule inside a phone's width, on the question's page and on Agentes" do
    @harness_machine.install("claude-code")
    denial = Harness::AllowRule::Denial.new(tool: "Bash", detail: "#{"a" * 120} --tudo")
    question = Question.record_denials([ denial ], run: runs(:resumed_agent)).sole
    acting_as(:owner) { question.respond(answer: "liberar sempre") }
    acting_as(:agent) { question.apply(how: "segui", prov: "observado", source: "SRC-0901") }

    { question_path(question) => "[data-rule-in-force]", settings_agents_path(agente: "claude-code") => "[data-agent-rule]" }.each do |path, rule|
      visit path
      assert_selector rule, text: "a" * 120
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, path
    end
  end
end

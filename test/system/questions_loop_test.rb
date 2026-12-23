require "application_system_test_case"

# The questions loop in a real browser (P4-10; D-09; spec/04 §5, the owner's pick L of `pergunta`; spec/07 §4): Responder
# e retomar answers a permission question in one click, grants its rule, and the run's card follows the resumed session
# live on the page until the agent's session ends; Retomar agora resumes an answered question through the gate's dialog
# with its key. Axe in both themes with the card on screen. The agent never runs: the scratch home's fake stands in.
class QuestionsLoopTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    @harness_machine.install_program("claude-code")
    @harness_machine.answer = ->(_call) { session_result }
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "answers a permission question in one click and follows the resumed session live, the rule granted" do
    visit question_path("ASK-0904")

    assert_selector "[data-note]", text: "Ao responder, o agente retoma a sessão e aplica na hora"
    assert_no_axe_violations

    within("[data-question-card]") { click_button "liberar sempre" }

    assert_selector "#toasts", text: "ASK-0904 respondida. O Claude Code retoma a sessão e aplica a resposta"
    assert_equal [ "respondida", "liberar sempre" ], questions(:github_issue).reload.then { [ it.status, it.answer ] }
    assert_equal [ "mcp__github__get_issue" ], harnesses(:claude_code).reload.allow_rules
    assert_selector "details[data-applied] summary", text: "Retomou a sessão · aplicando"

    run = Run.where(kind: "question_resume").order(:id).last
    within("[data-resume-run='run-#{run.id}']") do
      assert_selector "li[data-step=agent]", text: "Rodar o agente com a resposta"
      assert_selector "[data-run-state]", text: /na fila|rodando/
    end
    assert_no_axe_violations

    perform_enqueued_jobs

    assert_selector "[data-resume-run='run-#{run.id}'] [data-run-state]", text: "concluído"
    assert_selector "[data-question][data-status=respondida]"
    assert_no_selector "[data-question-card]"
    assert_selector "[data-after] button", text: "Retomar agora"
    assert_no_axe_violations
  end

  test "resumes an answered question with Retomar agora through the gate's dialog, by its key" do
    visit question_path("ASK-0902")

    assert_selector "details[data-applied] summary", text: "Retomou a sessão · aplicando"
    assert_selector "[data-resume-run=run-9107] [data-run-state]", text: "concluído"
    focus_page
    press "r"

    assert_selector "dialog#gate-dialog[data-gate=confirm]" do
      assert_selector "[data-gate-preview]", text: "Pergunta: “Qual farinha usar no teste de centeio?”"
    end
    within("dialog#gate-dialog") { click_button "Aceitar" }

    assert_selector "#toasts", text: "ASK-0902 respondida. O Claude Code retoma a sessão"
    run = Run.where(kind: "question_resume").order(:id).last
    assert_equal [ "ASK-0902", "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d" ], run.arguments.values_at("question", "session")
    assert_selector "[data-resume-run='run-#{run.id}'] [data-run-state]", text: /na fila|rodando/
  end

  test "keeps the step-0 outcome on a question asked in the owner's own session" do
    visit question_path("ASK-0901")

    assert_selector "[data-note]", text: "O agente aplica a resposta e grava como aplicou."
    within("[data-question-card]") { click_button "caio-demo" }

    assert_selector "#toasts", text: "ASK-0901 respondida."
    assert_selector "details[data-applied] summary", text: "Guardou a resposta"
    assert_no_selector "[data-resume-run]"
    assert_no_difference(-> { Run.where(kind: "question_resume").count }) { perform_enqueued_jobs }
  end

  %w[ light dark ].each do |scheme|
    test "shows the resumable card and the resumed state in the #{scheme} theme with axe" do
      emulate_color_scheme scheme
      visit question_path("ASK-0904")
      assert_no_axe_violations

      visit question_path("ASK-0902")
      assert_selector "[data-resume-run]"
      assert_no_axe_violations
    end
  end

  private
    # What the fake agent answers: a session of its own and one denial, which becomes a question for the owner.
    def session_result
      Memory::Runtime::Machine::Result.new(ok: true, code: 0, timed_out: false,
        out: JSON.generate({ "type" => "result", "session_id" => "b1c2d3e4-aaaa-4bbb-8ccc-d5e6f7a8b9c0",
          "permission_denials" => [ { "tool_name" => "Read", "tool_input" => { "file_path" => "/tmp/x" } } ] }))
    end

    def focus_page
      find("main h1").click
    end

    def press(key)
      page.driver.browser.action.send_keys(key).perform
    end
end

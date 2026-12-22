require "application_system_test_case"

# Documentos and the reader in a real browser on the bakery's demo artifact (spec/04 §4, E-17, O-08; the owner's picks B
# of `documentos` and C of `leitor`): the inbox, every original one row per document (L-05), the reader with what came
# out of the original on the left of its Original and Resumo tabs, and "Mostrar na pasta" by click and by key; axe in
# both themes.
class DocumentsTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper, ConnectedAgent

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    decisions(:forno_misto).update!(source: "SRC-0901")
    @launched = []
    @launcher = Original::InFolder.launcher
    Original::InFolder.launcher = ->(command) { @launched << command }
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  teardown { Original::InFolder.launcher = @launcher }

  test "opens the inbox from the sidebar and an original from every original's list" do
    within("aside") { click_link "Documentos" }

    assert_selector "h1", text: "Documentos"
    assert_equal %w[ SRC-0904 SRC-0905 ], all("[data-inbox] [data-document]").map { it["data-document"] }

    click_link "Todos os originais"
    assert_selector "[data-originals] [data-document]", count: 5
    assert_selector "[data-originals] [data-document=SRC-0901]", count: 1
    click_link "documento"
    assert_selector "[data-originals] [data-document]", count: 3

    click_link "Todos"
    find("[data-document=SRC-0901] a.link", text: "Reunião da obra").click
    assert_current_path "/documentos/SRC-0901"
    assert_selector "h1", text: "SRC-0901 · Reunião da obra"
  end

  test "puts what came out of the original on the left of its text, and switches Original and Resumo" do
    visit document_path("SRC-0901")

    facts, reader = [ find("[data-facts]"), find("[data-reader]") ].map(&:rect)
    assert_operator facts.x + facts.width, :<=, reader.x, "what came out of it sits left of the text"
    within("[data-facts]") { assert_link "DEC-0902", href: "/decisoes/DEC-0902" }
    within("[data-reader]") { assert_text "Caio-demo mostrou o **cronograma**" }

    within("[data-reader]") { click_link "Original" }
    assert_current_path "/documentos/SRC-0901?aba=original"
    within("[data-reader]") { assert_text "Caio-demo apresentou o cronograma da reforma da cozinha." }
  end

  test "Mostrar na pasta only shows the file, by click and by its key" do
    visit document_path("SRC-0901")

    click_button "Mostrar na pasta"
    assert_selector "#toasts .alert", text: "A pasta abriu com SRC-0901."

    # The key's answer is the same page with the same toast, so the page is marked first: the answer's page replaces the
    # marked body (or morphs it, P2-14, which drops the mark too), and only then is the second launch sure to have run
    # (issue #227).
    execute_script "document.body.dataset.answered = 'click'"
    assert_selector "body[data-answered=click]"
    find("body").send_keys("p")
    assert_no_selector "body[data-answered=click]"
    assert_selector "#toasts .alert", count: 1, text: "A pasta abriu com SRC-0901."
    assert_equal [ Original::InFolder.new(originals(:reuniao_obra)).command ] * 2, @launched
  end

  test "says the file is missing when it left its folder" do
    File.delete(Original::InFolder.new(originals(:manual_forno)).path)
    visit document_path("SRC-0905")

    within("[data-reveal=missing]") do
      assert_button "Mostrar na pasta", disabled: true
      assert_text "o arquivo não está na pasta"
    end
    assert_empty @launched
  end

  test "asks the agent for the inbox now, from the caixa and from the reader, and follows the job on the page" do
    @harness_machine.install_program("claude-code")
    connect_agent
    inbox = Original.inbox.count
    assert_operator inbox, :>, 0

    visit documents_path
    assert_selector "[data-inbox] [data-document]", count: 2

    click_button "Pedir ao agente agora"
    assert_selector "section[data-controller=live-job] h2", text: "Processamento da caixa de entrada"
    assert_no_selector "button[data-command=inbox-agent-run]"
    # The run's stream first, so the step's broadcasts reach the page while it follows.
    assert_selector "section[data-controller=live-job] turbo-cable-stream-source[connected]", visible: :all
    assert_no_selector "html[aria-busy]", visible: :all
    perform_enqueued_jobs
    assert_selector "section[data-controller=live-job] [data-run-state=concluido]"
    assert_selector "section[data-controller=live-job] li[data-step=agent][data-state=feito]"
    assert_text I18n.t("inbox_dump.agent.done", count: inbox)
    assert_selector "button[data-command=inbox-agent-run]", text: "Pedir ao agente agora"

    # The reader's summary-less original asks the same, by its key too, and the card follows the run that answers it.
    visit document_path("SRC-0904", aba: "resumo")
    assert_selector "[data-summary-empty] button", text: "Pedir ao agente agora"
    find("body").send_keys("a")
    assert_selector "section[data-controller=live-job] h2", text: "Processamento da caixa de entrada"
    assert_selector "section[data-controller=live-job] [role=status]", text: "na fila"
    assert_no_selector "[data-summary-empty] button"
    assert_selector "section[data-controller=live-job] turbo-cable-stream-source[connected]", visible: :all
    assert_no_selector "html[aria-busy]", visible: :all
    perform_enqueued_jobs
    assert_selector "section[data-controller=live-job] [data-run-state=concluido]"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Documentos and the reader in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit documents_path
      assert_selector "[data-inbox] [data-document]", count: 2
      assert_no_axe_violations

      visit documents_path(aba: "todos")
      assert_selector "[data-originals] [data-document]", count: 5
      assert_no_axe_violations

      visit document_path("SRC-0901")
      assert_selector "[data-reader-tab=resumo]"
      assert_no_axe_violations
    end
  end
end

# Documentos at a phone's width (E-21): what came out of the original above its text, nothing off the side, no keys.
class DocumentsMobileTest < MobileSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "stacks the reader in one column and keeps the lists on the screen" do
    visit document_path("SRC-0901")

    facts, reader = [ find("[data-facts]"), find("[data-reader]") ].map(&:rect)
    assert_operator facts.y + facts.height, :<=, reader.y
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_no_axe_violations

    visit documents_path
    assert_no_selector "[data-selected]"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations
  end
end

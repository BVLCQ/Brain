require "application_system_test_case"

# "O que o agente fez sozinho" in a real browser (D-03, P3-15): reached from Início and from the drawer, its rows walked
# by j/k with ↵ picking the closure below, and Desfazer taking a change back, in both themes; on a phone, by touch.
class DoneAloneTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    acting_as(:agent) do
      tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904")
      tasks(:centeio).close(evidence: evidences(:reuniao_obra), outcome: "Fornada de teste aprovada", prov: "observado", source: "SRC-0901")
    end
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  %w[ light dark ].each do |scheme|
    test "opens from Início and takes a change back with Desfazer, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      click_link "O agente fez 2 coisas sozinho hoje · ver e desfazer"

      assert_selector "h1", text: "O que o agente fez sozinho"
      assert_selector "header p", text: "Hoje · 2 ações · 2 em vigor"
      assert_selector "tbody tr", count: 2
      assert_selector "[data-signal-sources-off]",
        text: "Repositórios Git, Granola ou Google Agenda, pelo agente desligada: esse sinal parou de chegar, e o que ele fecharia vira proposta em Revisão."
      assert_no_axe_violations

      within("tbody tr:first-child") { click_button "Desfazer" }

      assert_selector "#toasts .alert", text: "Desfeito: fechou TASK-0901."
      assert_selector "tbody tr:first-child [data-undone]", text: "desfeito"
      assert_selector "header p", text: "Hoje · 2 ações · 1 em vigor"
      assert tasks(:forno).reload.open?
      assert_no_axe_violations
    end
  end

  test "walks the rows with j and k, and ↵ shows the picked one's closure" do
    visit activity_done_alone_path
    assert_selector "[data-closure] h2", text: "Fechamento · TASK-0901"

    send_keys "j"
    send_keys "j"
    assert_selector "tbody tr:nth-child(2)[data-selected]"
    send_keys :enter

    assert_selector "[data-closure] h2", text: "Fechamento · TASK-0905"
    assert_selector "[data-closure] dd", text: "Fornada de teste aprovada"
    assert_selector "tbody tr:nth-child(2)[aria-current=true][data-selected]"
    assert_no_selector "tbody tr:nth-child(1)[data-selected]"

    send_keys "k"
    assert_selector "tbody tr:nth-child(1)[data-selected]"
    cursor, picked = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("main tbody tr")].map((row) => [getComputedStyle(row).outlineStyle, getComputedStyle(row).backgroundColor])
    JS
    assert_equal "solid", cursor.first, "the row the keys are on has an outline"
    assert_equal "none", picked.first, "the picked row has none of its own"
    assert_not_equal cursor.last, picked.last, "the picked row's background sets it apart"
  end

  test "opens from the drawer's foot" do
    click_button "Atividade"
    within("#activity") do
      assert_selector "tbody tr [data-activity-evidence]", text: "evidência: card movido para Concluído"
      click_link "O que o agente fez sozinho hoje"
    end

    assert_selector "h1", text: "O que o agente fez sozinho"
  end

  private
    def send_keys(*keys)
      page.driver.browser.action.send_keys(*keys).perform
    end
end

# On a phone there are no keys (E-21): the table scrolls sideways and Desfazer takes a touch.
class DoneAloneMobileTest < MobileSystemTestCase
  setup do
    reduce_motion
    acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "takes a change back by touch" do
    visit activity_done_alone_path
    within("tbody tr:first-child") { click_button "Desfazer" }

    assert_selector "#toasts .alert", text: "Desfeito: fechou TASK-0901."
    assert_selector "tbody tr:first-child [data-undone]", text: "desfeito"
    assert_selector "[data-signal-sources-off]", text: /Repositórios Git, Granola ou Google Agenda, pelo agente desligada/
    assert_no_axe_violations
  end
end

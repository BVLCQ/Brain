require "application_system_test_case"

# Tarefas' writes in a real browser (P3-07; spec/04 §4, G-09, G-10, L-21; the owner's picks A of `tarefas` and `tarefa`):
# a card dragged to another column, a refused drag snapping back with the model's reason, the selected card's keys, and
# a task's page with Concluir, Reabrir, Descartar, Depois, Confirmar prazo and Para mim, each with its key, its toast and
# Desfazer. Axe in both themes over the new controls and dialogs.
class TaskWritesTest < ApplicationSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "drags a card to another column, and Desfazer puts it back" do
    visit tasks_path

    find("[data-card=TASK-0901]").drag_to find("[data-column=fazendo]")

    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 em Fazendo."
    assert_selector "[data-column=fazendo] [data-card=TASK-0901]"
    assert_equal "fazendo", Task.find_by_code!("TASK-0901").status

    within("#toasts") { click_button "Desfazer" }
    assert_selector "[data-column=aberta] [data-card=TASK-0901]"
    assert_equal "aberta", Task.find_by_code!("TASK-0901").status
  end

  test "snaps a refused drag back to its column, with the model's reason in a toast" do
    visit tasks_path

    find("[data-card=TASK-0902]").drag_to find("[data-column=fazendo]")

    assert_selector "#toasts .alert-error", text: "TASK-0902 segue bloqueada por TASK-0903 — resolva o bloqueio para movê-la"
    assert_selector "[data-column=aguardando] [data-card=TASK-0902]"
    assert_no_selector "[data-column=fazendo] [data-card=TASK-0902]"
    assert_equal "aberta", Task.find_by_code!("TASK-0902").status
    assert_empty Event.where(eventable: Task.find_by_code!("TASK-0902"))
  end

  test "opens Concluir for a card dropped on Feita, and reopens at once a done card dropped elsewhere" do
    visit tasks_path

    find("[data-card=TASK-0901]").drag_to find("[data-column=fechada]")
    within("dialog#form-dialog[open][data-form-dialog='actions.close']") do
      fill_in "Como foi", with: "conferido com o Heitor-demo"
      find_field("Como foi").send_keys [ :control, :enter ]
    end
    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 concluída."
    assert_equal "conferido com o Heitor-demo", Task.find_by_code!("TASK-0901").closure.how

    visit tasks_path
    find("[data-card=TASK-0901]").drag_to find("[data-column=aberta]")
    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 reaberta."
    assert_selector "[data-column=aberta] [data-card=TASK-0901]"
    assert_no_selector "dialog[open]"
    assert Task.find_by_code!("TASK-0901").open?
  end

  test "moves the selected card with ] and [, and opens its Concluir with d" do
    visit tasks_path

    assert_selector "[data-card=TASK-0905][data-selected]"
    send_keys :arrow_right
    assert_selector "[data-card=TASK-0901][data-selected] [aria-keyshortcuts=']']"
    assert_selector "[aria-keyshortcuts=']']", count: 1

    send_keys "]"
    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 em Fazendo."
    assert_equal "fazendo", Task.find_by_code!("TASK-0901").status

    visit tasks_path
    assert_selector "[data-card=TASK-0905][data-selected]"
    send_keys :arrow_right, :arrow_right
    assert_selector "[data-card=TASK-0908][data-selected]"
    send_keys "j"
    assert_selector "[data-card=TASK-0901][data-selected] [aria-keyshortcuts='[']"
    send_keys "["
    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 em A fazer."
    assert_equal "aberta", Task.find_by_code!("TASK-0901").status

    visit tasks_path
    send_keys :arrow_right
    assert_selector "[data-card=TASK-0901][data-selected]"
    send_keys "d"
    assert_selector "dialog#form-dialog[open][data-form-dialog='actions.close'] h2", text: "Concluir TASK-0901"
  end

  test "closes a task from its page with d, and Desfazer reopens it" do
    visit task_path("TASK-0908")

    send_keys "d"
    within("dialog#form-dialog[open]") do
      fill_in "Resultado", with: "cardápio impresso"
      until_answered { find_field("Resultado").send_keys [ :control, :enter ] }
    end

    assert_selector "#toasts .alert", text: "Tarefa TASK-0908 concluída."
    within("[data-fields]") { assert_text "cardápio impresso" }
    assert_selector "[aria-keyshortcuts=o]", text: "Reabrir"

    until_answered { within("#toasts") { click_button "Desfazer" } }
    assert_selector "[aria-keyshortcuts=d]", text: "Concluir"
    assert Task.find_by_code!("TASK-0908").open?
  end

  # Q-38: one press each, no dialog and no reason.
  test "drops a task with x and reopens it with o, at one press each, and Desfazer takes each back" do
    visit task_path("TASK-0901")

    until_answered { send_keys "x" }
    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 descartada."
    assert_selector "[data-dropped]", exact_text: "Descartada."
    assert_no_selector "dialog[open]"

    until_answered { within("#toasts") { click_button "Desfazer" } }
    assert_no_selector "[data-dropped]"
    assert Task.find_by_code!("TASK-0901").open?

    visit task_path("TASK-0906")
    until_answered { send_keys "o" }
    assert_selector "#toasts .alert", text: "Tarefa TASK-0906 reaberta."
    assert_selector "[aria-keyshortcuts=d]", text: "Concluir"
    assert_no_selector "dialog[open]"

    until_answered { within("#toasts") { click_button "Desfazer" } }
    assert_selector "[aria-keyshortcuts=o]", text: "Reabrir"
    assert Task.find_by_code!("TASK-0906").closed?
  end

  test "parks and unparks with z, confirms a suggested due date with c, and brings a watched task to his list with m" do
    visit task_path("TASK-0901")
    send_keys "z"
    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 foi para Depois."
    send_keys "z"
    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 saiu de Depois."
    assert_not Task.find_by_code!("TASK-0901").parked?

    visit task_path("TASK-0903")
    assert_selector "[data-fields] .text-sug-date", text: "qua 16/12 · sugerido"
    send_keys "c"
    assert_selector "#toasts .alert", text: "Prazo de TASK-0903 confirmado: qua 16/12."
    assert_no_selector "[data-fields] .text-sug-date"

    visit task_path("TASK-0904")
    send_keys "m"
    within("[data-fields]") { assert_text "Minhas" }
    assert_equal "voce", Task.find_by_code!("TASK-0904").owner.slug
  end

  test "warns on the page of the owner's own task on Observando (L-21)" do
    task = Current.set(presence: "owner") { Task.open(title: "Acompanhar a entrega do fermento", list: "watching") }

    visit task_path(task)

    assert_selector "[data-list-warning]", text: "Atenção: ela está em Observando com você como dono"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA over the board's card controls, a task's controls, Concluir and a dropped task in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit tasks_path
      assert_selector "[data-card=TASK-0901] [data-card-controls] button[aria-label='Mover para Fazendo']"
      assert_no_axe_violations

      visit task_path("TASK-0903")
      assert_selector "button", text: "Confirmar prazo"
      assert_no_axe_violations

      visit new_task_closure_path("TASK-0901")
      assert_selector "dialog#form-dialog[open]"
      assert_no_axe_violations

      visit task_path("TASK-0901")
      send_keys "x"
      assert_selector "[data-dropped]"
      assert_no_axe_violations
    end
  end
end

# A phone (E-21): no drag and no keys, and the card's buttons move it the same way.
class TaskWritesMobileTest < MobileSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
  end

  test "moves a card with its → button, and shows the task's controls without keys" do
    visit tasks_path

    within("[data-card=TASK-0901]") { click_button "Mover para Fazendo" }

    assert_selector "#toasts .alert", text: "Tarefa TASK-0901 em Fazendo."
    assert_selector "[data-column=fazendo] [data-card=TASK-0901]"
    assert_no_selector "[data-card] [aria-keyshortcuts]"

    visit task_path("TASK-0901")
    assert_selector "a", text: "Concluir"
    assert_selector "button", text: "Descartar"
    assert_no_axe_violations
  end
end

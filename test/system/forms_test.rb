require "application_system_test_case"

# The owner's forms in a real browser, one per family of E-forms-map (E-15, L-06, U11; P3-03): Tarefas (open and edit),
# Pessoas, Planejamento's deliverable and Conquistas' win. A date and a duration are read by the server as they are
# typed, a combobox picks by typing (and creates a person without leaving the form), an edit sends only what changed,
# and every key presses a visible control. Monday 14 December 2026, noon in the machine's zone.
class FormsTest < ApplicationSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  # -- Tarefas: open ----------------------------------------------------------------------------------------------------

  test "opens Nova tarefa with n, reads a natural date and a duration as they are typed, and creates the task" do
    visit tasks_path
    focus_page
    press "n"

    assert_selector "dialog[open] h2", text: "Nova tarefa"
    assert_selector "[data-form-preview=due]", text: "sem prazo"
    fill_in "Título", with: "Ligar para a farinheira"

    fill_in "Prazo", with: "sex"
    assert_selector "[data-form-preview=due]", text: "→ sex 18/12 · em 4 dias"
    fill_in "Prazo", with: "+3d"
    assert_selector "[data-form-preview=due]", text: "→ qui 17/12 · em 3 dias"
    fill_in "Prazo", with: "29/02"
    assert_selector "[data-form-preview=due].text-error", text: "data inexistente: '29/02' não existe no calendário de 2027"
    fill_in "Prazo", with: "20/12"
    assert_selector "[data-form-preview=due]:not(.text-error)", text: "→ dom 20/12 · em 6 dias"

    fill_in "Esforço", with: "1h30"
    assert_selector "[data-form-preview=effort]", text: "→ 1h30"
    fill_in "Esforço", with: "meia hora"
    assert_selector "[data-form-preview=effort].text-error", text: "duração inválida: 'meia hora'"
    fill_in "Esforço", with: "1d"
    assert_selector "[data-form-preview=effort]", text: "→ 8h"

    pick "Projeto", "refor", "Reforma da loja"
    pick "Pessoas", "mari", "Marina-demo"
    pick "Pessoas", "heit", "Heitor-demo"
    assert_selector "[data-combobox-target=chip]", text: "Marina-demo"
    assert_selector "[data-combobox-target=chip]", text: "Heitor-demo"
    select "alta", from: "Prioridade"

    until_answered { press [ :control, :enter ] }

    assert_selector "h1", text: /TASK-\d+ · Ligar para a farinheira/
    assert_selector "#toasts", text: /Tarefa TASK-\d+ criada\./
    task = Task.order(:id).last
    assert_equal [ Date.new(2026, 12, 20), 480, "PROJ-91", "alta" ], [ task.due_on, task.effort_minutes, task.project.code, task.priority ]
    assert_equal %w[ heitor-demo marina-demo ], task.people.map(&:slug).sort
  end

  test "opens a form on its first field, so what he types next goes there" do
    visit tasks_path
    focus_page
    press "n"
    assert_selector "dialog[open] input[name='task[title]']:focus"
    page.driver.browser.action.send_keys("Pesar a farinha").perform
    assert_field "Título", with: "Pesar a farinha"
  end

  # Concluir's first field is optional, so a second ↵ would close the task with nothing said.
  test "sends nothing by the ↵ that opened a form, held or pressed again, and by the next one once he typed" do
    visit task_path("TASK-0901")
    execute_script("document.querySelector('[data-command=task-close]').focus()")
    hold_enter
    assert_selector "dialog[open] input[name='task[how]']:focus"
    page.driver.browser.action.send_keys(:enter).perform
    assert_selector "dialog[open] input[name='task[how]']:focus"
    assert tasks(:forno).reload.open?

    page.driver.browser.action.send_keys("conferido").perform
    until_answered { page.driver.browser.action.send_keys(:enter).perform }
    assert_selector "#toasts", text: "Tarefa TASK-0901 concluída."
    assert_equal "conferido", tasks(:forno).reload.closure.how
  end

  test "sends by ↵ what was dictated or pasted from the menu, which presses no key" do
    visit task_path("TASK-0901")
    execute_script("document.querySelector('[data-command=task-close]').focus()")
    page.driver.browser.action.send_keys(:enter).perform
    assert_selector "dialog[open] input[name='task[how]']:focus"
    page.driver.browser.execute_cdp("Input.insertText", text: "conferido por voz")

    until_answered { page.driver.browser.action.send_keys(:enter).perform }
    assert_selector "#toasts", text: "Tarefa TASK-0901 concluída."
    assert_equal "conferido por voz", tasks(:forno).reload.closure.how
  end

  test "says so when the list cannot come, draws no page in its place, and goes on once it can" do
    visit tasks_path
    focus_page
    press "n"
    session = page.driver.browser.manage.cookie_named("_brain_session")
    page.driver.browser.manage.delete_cookie("_brain_session")
    box = find("input[role=combobox][aria-controls=task_people_listbox]")
    status = box.find(:xpath, "ancestor::div[@data-controller='combobox']").find("[role=status]", visible: :all)

    box.fill_in with: "mari"
    assert_selector "dialog[open] [data-combobox-target=status]:not(.sr-only)", text: I18n.t("forms.combobox.refused"), count: 1
    assert_no_selector "#task_people_listbox", visible: true
    assert_equal "", find("#task_people_listbox", visible: :all)["innerHTML"].strip

    page.driver.browser.manage.add_cookie(session)
    box.fill_in with: "marin"
    assert_selector "#task_people_listbox [role=option]", text: "Marina-demo"
    assert_equal "", status.text(:all)
    assert_includes status[:class], "sr-only"
  end

  test "creates a person from the combobox without leaving the form, and picks them" do
    visit new_task_path

    fill_in "Título", with: "Combinar a entrega"
    box = find("input[role=combobox][aria-controls=task_people_listbox]")
    box.fill_in with: "Fulana de Tal"
    assert_selector "#task_people_listbox [role=option]", text: "Nova pessoa: Fulana de Tal"
    assert_no_selector "#task_people_listbox [role=option][data-value]"

    assert_difference -> { Event.where(action: "person_added").count }, 1 do
      box.send_keys :enter
      assert_selector "[data-combobox-target=chip]", text: "Fulana de Tal"
    end
    assert_equal "fulana-de-tal", find("input[name='task[people][]'][value=fulana-de-tal]", visible: :all).value
    assert_text "Fulana de Tal entrou nas pessoas."
    assert_selector "dialog[open] h2", text: "Nova tarefa"

    # Submitted at once: the refresh the new person's event brings is the one Turbo skips (the request is named), so it
    # never lands on the page the owner is leaving.
    until_answered { click_button "Criar tarefa" }
    assert_selector "h1", text: /Combinar a entrega/
    assert_equal %w[ fulana-de-tal ], Task.order(:id).last.people.map(&:slug)
    assert_equal "Fulana de Tal", Person.find_by!(slug: "fulana-de-tal").name
  end

  test "creates a person by clicking the option, and takes a chip back with its button" do
    visit new_task_path

    fill_in "Título", with: "Combinar a entrega"
    find("input[role=combobox][aria-controls=task_people_listbox]").fill_in with: "Beltrana"
    find("#task_people_listbox [role=option]", text: "Nova pessoa: Beltrana").click
    assert_selector "[data-combobox-target=chip]", text: "Beltrana"

    click_button "Remover Beltrana"
    assert_no_selector "[data-combobox-target=chip]"
    assert Person.exists?(slug: "beltrana")
  end

  test "truncates a long chip inside its field, and keeps its remove button whole" do
    visit edit_task_path("TASK-0902")
    chip = find("[data-combobox-target=chip][data-value='TASK-0903']")
    # A label longer than any font makes the fixture's: the CI runner's wider fonts once pushed the button out of the box.
    execute_script("arguments[0].textContent = arguments[1]", chip.find("[data-chip-label]"), "Receber o orçamento " * 8)

    box = evaluate_script("(() => { const b = document.querySelector('#form-dialog .modal-box'); return [b.scrollWidth, b.clientWidth] })()")
    assert_operator box.first, :<=, box.last, "the dialog never scrolls sideways"
    size = evaluate_script("(() => { const r = arguments[0].getBoundingClientRect(); return [r.width, r.height] })()",
      chip.find("button[data-action='combobox#remove']"))
    assert_equal [ 24, 24 ], size
  end

  test "walks the options with the arrow keys, closes only the list with Esc, then cancels the dialog with Esc" do
    visit tasks_path
    focus_page
    press "n"
    box = find("input[role=combobox][aria-controls=task_people_listbox]")

    box.click
    assert_selector "#task_people_listbox [role=option]", minimum: 3
    assert_equal "true", find("#task_people_listbox [role=option]:first-child")["aria-selected"]
    box.send_keys :down
    assert_equal "true", all("#task_people_listbox [role=option]")[1]["aria-selected"]
    box.send_keys :up, :up
    assert_equal "true", all("#task_people_listbox [role=option]").last["aria-selected"]

    box.send_keys :escape
    assert_no_selector "#task_people_listbox [role=option]", visible: :visible
    assert_selector "dialog[open] h2", text: "Nova tarefa"

    box.send_keys :escape
    assert_no_selector "dialog[open]"
    assert_current_path "/tarefas"
  end

  test "shows a refused save with everything typed kept and the refusal beside its field" do
    visit new_task_path
    fill_in "Título", with: "Fechar o mês"
    fill_in "Prazo", with: "depois de amanhã"
    pick "Projeto", "natal", "Cardápio de Natal"

    until_answered { click_button "Criar tarefa" }

    assert_selector "[data-field=due] [data-field-error]", text: /data não reconhecida: 'depois de amanhã'/
    assert_field "Título", with: "Fechar o mês"
    assert_field "Prazo", with: "depois de amanhã"
    assert_selector "[data-combobox-target=chip]", text: "Cardápio de Natal"
    assert_equal 0, Task.where(title: "Fechar o mês").count

    fill_in "Prazo", with: "sex"
    until_answered { click_button "Criar tarefa" }
    assert_selector "h1", text: /Fechar o mês/
  end

  test "keeps a refused dialog, its refusal and what the owner types next when an agent's write refreshes the page" do
    visit new_task_path
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    fill_in "Título", with: "Primeira versão"
    fill_in "Prazo", with: "31/02"
    until_answered { click_button "Criar tarefa" }

    assert_selector "dialog[open] [data-field=due] [data-field-error]", text: "data inexistente: '31/02' não existe no calendário de 2027"
    fill_in "Título", with: "Texto corrigido pelo dono"
    task = nil
    until_refreshed do
      task = Current.set(presence: "agent", actor_name: "claude-code") { Task.open(title: "Agente escreveu algo", prov: "observado", source: "SRC-0007") }
    end

    assert_selector "[data-card=#{task.code}]", visible: :all
    assert_selector "dialog[open] h2", text: "Nova tarefa"
    assert_field "Título", with: "Texto corrigido pelo dono"
    assert_field "Prazo", with: "31/02"
    assert_selector "dialog[open] [data-field=due] [data-field-error]", text: "data inexistente: '31/02' não existe no calendário de 2027"

    fill_in "Prazo", with: "sex"
    until_answered { click_button "Criar tarefa" }
    assert_selector "h1", text: /TASK-\d+ · Texto corrigido pelo dono/
  end

  test "offers only the chosen project's deliverables" do
    visit new_task_path
    deliverables = find("input[role=combobox][aria-controls=task_deliverable_listbox]")
    deliverables.click
    assert_selector "#task_deliverable_listbox [role=option][data-value^='PROJ-91.']"
    deliverables.send_keys :escape

    pick "Projeto", "natal", "Cardápio de Natal"
    assert_selector "[data-combobox-target=chip][data-value='PROJ-92']"
    deliverables.click

    assert_selector "#task_deliverable_listbox [role=option]", minimum: 1
    assert_equal %w[ PROJ-92.1 PROJ-92.2 ], all("#task_deliverable_listbox [role=option]").map { it["data-value"] }.sort
  end

  # -- Tarefas: edit ----------------------------------------------------------------------------------------------------

  test "edits a task with e, sending only the fields that changed, and the rest stays" do
    visit task_path("TASK-0901")
    focus_page
    press "e"

    assert_selector "dialog[open] h2", text: "Editar TASK-0901"
    assert_field "Título", with: "Conferir o forno a lenha"
    assert_field "Prazo", with: "2026-12-18"
    assert_selector "[data-form-preview=due]", text: "→ sex 18/12 · em 4 dias"
    assert_field "Esforço", with: "1h30"

    capture_submitted_fields
    fill_in "Esforço", with: "2h"
    until_answered { click_button "Salvar" }

    assert_selector "#toasts", text: "Tarefa TASK-0901 atualizada."
    assert_equal [ "task[effort]" ], submitted_fields
    task = tasks(:forno).reload
    assert_equal [ 120, Date.new(2026, 12, 18), "alta", "Conferir o forno a lenha" ], [ task.effort_minutes, task.due_on, task.priority, task.title ]
    assert_equal %w[ task_updated ], task.events.order(:id).last(1).map(&:action)
  end

  test "clears a field that was emptied, and sends nothing else" do
    visit edit_task_path("TASK-0902")
    capture_submitted_fields

    click_button "Remover Reforma da loja"
    assert_no_selector "[data-combobox-target=chip]", text: "Reforma da loja"
    until_answered { click_button "Salvar" }

    assert_selector "#toasts", text: "Tarefa TASK-0902 atualizada."
    assert_equal [ "task[project]" ], submitted_fields
    task = tasks(:forno_novo).reload
    assert_nil task.project
    assert_nil task.deliverable
  end

  test "opens Prazo with t, and clears the due date by emptying it" do
    visit task_path("TASK-0901")
    focus_page
    press "t"

    assert_selector "dialog[open] h2", text: "Prazo de TASK-0901"
    assert_selector "[data-field]", count: 1
    capture_submitted_fields
    fill_in "Prazo", with: ""
    assert_selector "[data-form-preview=due]", text: "sem prazo"
    until_answered { click_button "Salvar prazo" }

    assert_selector "#toasts", text: "Tarefa TASK-0901 atualizada."
    assert_equal [ "task[due]" ], submitted_fields
    assert_nil tasks(:forno).reload.due_on
  end

  test "says nothing changed, and records nothing, when the owner saves an edit he did not touch" do
    visit edit_task_path("TASK-0901")

    assert_no_difference -> { Event.count } do
      until_answered { click_button "Salvar" }
      assert_selector "#toasts", text: "Nada mudou em TASK-0901."
    end
  end

  # -- Pessoas ----------------------------------------------------------------------------------------------------------

  test "adds a person from Pessoas with n, with aliases, and opens their page" do
    visit people_path
    focus_page
    press "n"

    assert_selector "dialog[open] h2", text: "Nova pessoa"
    fill_in "Nome", with: "Gilberto Nunes"
    fill_in "Apelidos", with: "Gil, Giba"
    fill_in "Papel", with: "padeiro"
    fill_in "Relação", with: "equipe"
    until_answered { press [ :control, :enter ] }

    assert_selector "h1", text: "Gilberto Nunes"
    assert_current_path "/pessoas/gilberto-nunes"
    assert_equal %w[ Giba Gil ], Person.find_by!(slug: "gilberto-nunes").aliases.map(&:name).sort
  end

  test "refuses a person someone already is, beside the name, and adds the homonym with an id curto of its own" do
    visit new_person_path
    fill_in "Nome", with: "Marina-demo"
    until_answered { click_button "Adicionar pessoa" }

    assert_selector "[data-field=name] [data-field-error]",
      text: "'Marina-demo' já é marina-demo; se for outra pessoa, adicione-a com um id curto próprio, diferente de marina-demo"
    assert_field "Nome", with: "Marina-demo"

    fill_in "Id curto", with: "marina-outra"
    until_answered { click_button "Adicionar pessoa" }
    assert_selector "h1", text: "Marina-demo"
    assert_current_path "/pessoas/marina-outra"
  end

  # -- Planejamento -----------------------------------------------------------------------------------------------------

  test "adds a deliverable to the project's branch with n, with a due date read by the server" do
    visit "/planejamento/PROJ-91"
    focus_page
    press "n"

    assert_selector "dialog[open] h2", text: "Novo entregável"
    fill_in "Título", with: "Contrato do fornecedor"
    fill_in "Prazo", with: "20/12"
    assert_selector "[data-form-preview=due]", text: "→ dom 20/12 · em 6 dias"
    fill_in "Peso", with: "3"
    until_answered { click_button "Adicionar entregável" }

    assert_selector "#toasts", text: /Entregável PROJ-91\.\d+ adicionado\./
    deliverable = projects(:reforma).deliverables.order(:id).last
    assert_equal [ "Contrato do fornecedor", Date.new(2026, 12, 20), 3 ], [ deliverable.title, deliverable.due_on, deliverable.weight ]
  end

  # -- Conquistas -------------------------------------------------------------------------------------------------------

  test "records a win from Conquistas with n" do
    visit wins_path
    focus_page
    press "n"

    assert_selector "dialog[open] h2", text: "Registrar conquista"
    fill_in "Título", with: "Primeira fornada vendida"
    fill_in "Referência", with: "TASK-0901"
    fill_in "Resultado", with: "42 pães em duas horas"
    until_answered { click_button "Registrar" }

    assert_selector "#toasts", text: /Conquista WIN-\d+ registrada\./
    assert_equal "TASK-0901", Win.order(:id).last.ref.code
  end

  # -- both themes, and the phone ---------------------------------------------------------------------------------------

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on every form, with the combobox open, in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      [ new_task_path, edit_task_path("TASK-0902"), due_task_path("TASK-0901"), new_person_path, new_project_deliverable_path("PROJ-91"), new_win_path ].each do |path|
        visit path
        assert_selector "dialog[open]"
        assert_no_axe_violations
      end

      visit new_task_path
      fill_in "Prazo", with: "29/02"
      assert_selector "[data-form-preview=due].text-error"
      find("input[role=combobox][aria-controls=task_people_listbox]").click
      assert_selector "#task_people_listbox [role=option]", minimum: 3
      assert_no_axe_violations
    end
  end

  test "keeps a key for every control the form draws, and shows them under Shift" do
    visit new_task_path

    within("dialog#form-dialog") do
      assert_equal "Meta+Enter Control+Enter", find("button[type=submit]")["aria-keyshortcuts"]
      assert_equal "Escape", find("a[data-dialog-target=dismiss]")["aria-keyshortcuts"]
    end
  end

  private
    # ↵ held on the control: the key repeats, with no key up, until the form has long been open.
    def hold_enter
      key = { key: "Enter", code: "Enter", windowsVirtualKeyCode: 13 }
      send = ->(type, **more) { page.driver.browser.execute_cdp("Input.dispatchKeyEvent", type:, **key, **more) }
      send.("keyDown", text: "\r")
      assert_selector "dialog[open] input:focus"
      10.times { send.("keyDown", text: "\r", autoRepeat: true) }
      send.("keyUp")
    end

    def focus_page
      find("main h1").click
    end

    # A key, or a chord given as an array (the control key held down while the other goes).
    def press(*keys)
      if keys.first.is_a?(Array)
        modifier, *rest = keys.first
        page.driver.browser.action.key_down(modifier).send_keys(*rest).key_up(modifier).perform
      else
        page.driver.browser.action.send_keys(*keys).perform
      end
    end

    # Types in a combobox and picks the option the server lists, with the keyboard.
    def pick(label, text, option)
      box = find_field(label, match: :first)
      box.fill_in with: text
      assert_selector "[role=listbox]:not([hidden]) [role=option]", text: option
      find("[role=listbox]:not([hidden]) [role=option]", text: option).click
    end

    # What the browser is about to post, read when the form is submitted, after the form's own handler has left out what
    # did not change.
    def capture_submitted_fields
      page.execute_script(<<~JS)
        const form = document.querySelector("#form-dialog form")
        form.addEventListener("submit", () => { window.__submitted = [...new FormData(form).keys()].filter((name) => !["authenticity_token", "_method"].includes(name)) })
      JS
    end

    def submitted_fields
      page.evaluate_script("window.__submitted").uniq.sort
    end
end

# The forms at a phone's width (E-21): the dialog is a sheet from the bottom, one column, with the fields reachable.
class FormsMobileTest < MobileSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "stacks Nova tarefa in one column, inside the screen, with its submit button reachable" do
    visit new_task_path

    assert_selector "dialog[open] h2", text: "Nova tarefa"
    fields = all("[data-field]").map { it.rect }
    assert_equal 1, fields.map(&:x).uniq.size, "one column"
    assert_operator fields.map { it.x + it.width }.max, :<=, 390

    fill_in "Prazo", with: "sex"
    assert_selector "[data-form-preview=due]", text: "→ sex 18/12 · em 4 dias"
    assert_button "Criar tarefa"
    assert_not page.evaluate_script("document.documentElement.scrollWidth > document.documentElement.clientWidth")
    assert_no_axe_violations
  end
end

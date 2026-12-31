require "application_system_test_case"

# The processes' writes in a real browser (P3-11a, K-02; the owner's pick C of `processos`): Novo processo with n over
# Processos, the form refused with what was typed, Editar with e sending only what changed, the maturity buttons of the
# detail, Aposentar with x through the reason gate (Esc keeps the process) and Trazer de volta with o, each landing on
# the process's page with its toast and Desfazer. Every key presses a visible control; axe in both themes.
class ProcessesWritesTest < ApplicationSystemTestCase
  include TaskTestHelper

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
    end
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "creates a process with n over Processos, lands on its page with a toast, and takes it back with Desfazer" do
    visit "/portfolio/processos"
    focus_page
    press "n"

    assert_selector "dialog[open] h2", text: "Novo processo"
    assert_selector "dialog[open] p", text: "As horas por mês são calculadas: duração × vezes por mês × executores."
    fill_in "Nome", with: "Recebimento de insumos"
    pick "Área", "pro", "Produção"
    select "semanal", from: "Frequência"
    fill_in "Duração", with: "1h30"
    assert_selector "[data-form-preview=duration]", text: "→ 1h30"
    click_button "Criar processo"

    assert_selector "h2", text: /PROC-\d+ · Recebimento de insumos/
    process = Processes::Process.find_by!(title: "Recebimento de insumos")
    assert_current_path "/portfolio/processos/#{process.code}"
    assert_equal [ "producao", "semanal", 90, "ativo" ], [ process.area_slug, process.recurrence, process.duration_minutes, process.status ]
    within("#toasts") { assert_text "#{process.code} registrado." }

    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito"
    assert_equal "aposentado", process.reload.status
    assert_selector "[data-retired]", text: /Aposentado: /
  end

  test "puts Novo processo back with what was typed when the server refuses the save, the refusal beside Nome" do
    visit "/portfolio/processos"
    focus_page
    press "n"
    assert_selector "dialog[open] h2", text: "Novo processo"
    assert_selector "dialog[open] input[name='title'][required]", count: 1 # required: the browser refuses a blank name itself

    fill_in "Nome", with: "Primeira\u2028segunda"
    select "mensal", from: "Frequência"
    click_button "Criar processo"

    assert_selector "dialog[open] h2", text: "Novo processo" # the form comes back over the page
    assert_selector "dialog[open] [data-field=title] [data-field-error]", text: "título: use uma linha só, não vazia"
    assert_no_text "process_added" # never the event's name
    assert_field "Nome", with: "Primeira\u2028segunda"
    assert_select "Frequência", selected: "mensal"
    assert_no_text "translation missing"
    assert_equal 2, Processes::Process.count, "a refused save records nothing"
  end

  test "edits with e sending only what changed, sets the maturity from the buttons, retires with x through the reason gate and brings it back with o" do
    process = processes_processes(:caixa)
    visit "/portfolio/processos/#{process.code}"
    focus_page
    press "e"

    assert_selector "dialog[open] h2", text: "Editar #{process.code}"
    fill_in "Nome", with: "Fechar o caixa da semana"
    press [ :control, :enter ]

    assert_selector "#toasts", text: "#{process.code} atualizado."
    assert_selector "h2", text: "#{process.code} · Fechar o caixa da semana"
    assert_equal %w[ title ], process.events.sole.particulars["after"].keys, "only the title went"

    within("[data-maturity]") { click_button "4" }
    assert_selector "#toasts", text: "#{process.code} atualizado."
    assert_selector "[data-maturity='4'] button[aria-pressed='true']", text: "4"
    assert_equal 4, process.reload.maturity

    focus_page
    press "x"
    assert_selector "dialog#gate-dialog[open] h2", text: "Motivo"
    assert_selector "dialog#gate-dialog[open] [data-gate-act]", text: "Aposentar este processo"
    press :escape
    assert_no_selector "dialog#gate-dialog[open]"
    assert_no_selector "html[aria-busy]", visible: :all
    assert_equal "ativo", process.reload.status, "Esc writes nothing"

    focus_page
    press "x"
    within("dialog#gate-dialog[open]") do
      assert_selector "textarea[required]", count: 1 # the browser refuses an empty reason itself
      fill_in "Motivo (obrigatório)", with: "   "
      until_read
      press [ :control, :enter ]
      assert_selector "[data-gate-error='reason']", text: /motivo/
      fill_in "Motivo (obrigatório)", with: "o forno novo chega antes"
      until_read
      press [ :control, :enter ]
    end

    assert_selector "#toasts", text: "#{process.code} aposentado."
    assert_selector "[data-retired]", text: "Aposentado: o forno novo chega antes"
    assert_equal "aposentado", process.reload.status
    assert_equal 1, Approval.where(command: "processes.retire").count

    focus_page
    press "o"
    assert_selector "#toasts", text: "#{process.code} voltou a ativo."
    assert_no_selector "[data-retired]"
    assert_equal "ativo", process.reload.status

    focus_page
    press "x"
    within("dialog#gate-dialog[open]") do
      fill_in "Motivo (obrigatório)", with: "de novo"
      until_read
      press [ :control, :enter ]
    end
    assert_selector "#toasts", text: "#{process.code} aposentado."
    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito"
    assert_equal "ativo", process.reload.status
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the forms, the gate and the pages in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit "/portfolio/processos"
      assert_selector "a[href='/processes/add']", text: "Novo processo"
      assert_no_axe_violations

      visit "/processes/add"
      assert_selector "dialog[open] h2", text: "Novo processo"
      assert_no_axe_violations

      visit "/portfolio/processos/PROC-0091"
      focus_page
      press "e"
      assert_selector "dialog[open] h2", text: "Editar PROC-0091"
      assert_no_axe_violations
      press :escape
      assert_current_path "/portfolio/processos/PROC-0091"
      assert_no_selector "html[aria-busy]", visible: :all # the visit Cancelar started is done before the next key
      assert_no_selector "dialog#form-dialog[open]"

      focus_page
      press "x"
      assert_selector "dialog#gate-dialog[open]"
      assert_no_axe_violations
    end
  end

  private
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
end

# The processes' dialogs at a phone's width (E-21): a sheet inside the screen with its submit reachable, no keys, and
# the page under it on the screen.
class ProcessesWritesMobileTest < MobileSystemTestCase
  include TaskTestHelper

  setup do
    acting_as(:owner) { extensions(:processes).turn_on }
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "keeps the pages and the dialogs inside the screen at a phone's width" do
    [ "/portfolio/processos", "/portfolio/processos/PROC-0091" ].each do |path|
      visit path
      assert_selector "h1", text: "Portfólio"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "#{path}: nothing runs off the side"
    end
    assert_selector "[data-maturity] .join"
    assert_no_axe_violations

    visit "/processes/add"
    assert_selector "dialog[open] h2", text: "Novo processo"
    box = find("dialog#form-dialog[open] .modal-box").rect
    assert_operator box.x + box.width, :<=, 390, "the dialog stays inside the screen"
    assert_selector "button[type=submit]", text: "Criar processo"
    assert_no_axe_violations
  end
end

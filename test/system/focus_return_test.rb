require "application_system_test_case"

# Where the keys are after a page he asked for has come (WCAG 2.4.3; ui-style.md §8): on what he left by, on what is wrong, or on what took
# its place; never lost at the top of the page. Each act is pressed with Enter, as somebody without a mouse presses it.
class FocusReturnTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "goes back to the control that opened a form, when he gives the form up" do
    visit task_path("TASK-0901")
    enter_on "[data-command=task-edit]"
    assert_selector "dialog[open] input[name='task[title]']:focus"

    press :escape
    assert_no_selector "dialog[open]"
    assert_selector "[data-command=task-edit]:focus"
  end

  test "goes to the field that a refusal is about, in a form and in a gate" do
    visit new_task_path
    fill_in "Título", with: "Fechar o mês"
    fill_in "Prazo", with: "depois de amanhã"
    until_answered { enter_on "dialog[open] [type=submit]" }
    assert_selector "dialog[open] input[name='task[due]'][aria-invalid=true][aria-describedby~=task_due_error]:focus"

    visit settings_developer_mode_path
    click_on "Ligar o modo desenvolvedor"
    fill_in "Digite ok para confirmar", with: "talvez"
    enter_on "dialog[open] [data-command=gate-submit]"
    assert_selector "[data-gate-error=typed]"
    assert_selector "dialog#gate-dialog[open] input[aria-invalid=true]:focus"
  end

  test "stays with the card that he moved" do
    visit tasks_path
    card = first("[data-card-move]").ancestor("article")[:id]
    until_answered { enter_on "##{card} [data-card-move]" }

    assert evaluate_script("document.activeElement.closest('article')?.id") == card, "the focus is on #{evaluate_script("document.activeElement.outerHTML.slice(0, 200)")}"
  end

  test "goes back to where he was once a toast is dismissed, and to the field once a chip is" do
    visit tasks_path
    execute_script(<<~JS)
      document.querySelector("#toasts").innerHTML = '<div class="alert" data-controller="toast"><button data-action="toast#dismiss">Fechar</button></div>'
    JS
    assert_selector "#toasts button"
    execute_script("document.querySelector('main a[href]').focus()")
    enter_on "#toasts button"
    assert_no_selector "#toasts .alert"
    assert_selector "main a[href]:focus"

    visit edit_task_path("TASK-0901")
    find("input[role=combobox][aria-controls=task_people_listbox]").fill_in with: "marina"
    find("#task_people_listbox [role=option]", match: :first).click
    enter_on "[data-field=people] [data-combobox-target=chip] button"
    assert_selector "input[role=combobox][aria-controls=task_people_listbox]:focus"
  end

  test "says that the jump menu found nothing, in a status that was there before" do
    press_jump
    assert_selector "#jump [role=status]", text: "", visible: :all
    find("#jump-query").fill_in with: "zzzzqq"
    assert_selector "#jump [role=status]", text: /\S/, visible: :all
  end

  # By the Tab key, which brings into view only the line of a text box where the caret is (WCAG 2.4.11). The outline is 2 px, 2 px away.
  test "keeps the whole of the field the keys are on above the presses, its outline too" do
    acting_as(:owner) { extensions(:processes).turn_on }
    visit extension_command_form_path("processes/add")
    assert_selector "dialog#form-dialog[open] input:focus"
    fields = 0
    20.times do
      # The dialog scrolls in the frame after the key.
      name, under, inside = page.evaluate_async_script(<<~JS)
        const done = arguments[arguments.length - 1]
        requestAnimationFrame(() => requestAnimationFrame(() => {
          const it = document.activeElement, row = document.querySelector("dialog[open] .modal-action")
          done([ it.name || it.id, it.getBoundingClientRect().bottom + 4 - row.getBoundingClientRect().top, row.contains(it) ])
        }))
      JS
      break if inside
      fields += 1
      assert_operator under, :<=, 0, name
      page.driver.browser.action.send_keys(:tab).perform
    end
    assert_operator fields, :>, 8, "the keys walked the form"
  end

  private
    def enter_on(selector)
      find(selector, match: :first)
      execute_script("document.querySelector(arguments[0]).focus()", selector)
      press :enter
    end

    def press(key) = page.driver.browser.action.send_keys(key).perform

    def press_jump = find("#shell-sidebar button", text: "Ir para").click
end

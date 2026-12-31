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
    until_read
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

  # Each row of the page has a Desfazer, told apart only by the address of its form.
  test "undoes one act with two Enters, and stands on its row" do
    undone = undoable_rows.second
    posts = posts_during do
      until_answered { enter_on "##{undone} [data-command=undo-entry]" }
      assert_selector "tr##{undone}:focus"
      assert_selector "tr##{undone} [data-undone]"
      press :enter
    end

    assert_equal 1, posts.size, posts.inspect
  end

  test "a held Enter acts once, even where the same control comes back under it" do
    visit settings_extensions_path
    execute_script("document.querySelector('#extension-slack').focus()")
    posts = posts_during do
      until_answered { hold_enter }
      5.times { hold_enter(repeats: true) }
      assert_selector "#extension-slack [data-extension-state=on]"
    end

    assert_equal [ "/configuracoes/extensoes/slack/ligar" ], posts, "the focused card's own switch, once"
  end

  test "a switch that he pressed by the keys comes back as another control, so the keys leave it" do
    visit settings_extensions_path
    until_answered { enter_on "#extension-slack [data-command=extension-switch]" }

    assert_selector "#extension-slack [data-extension-state=on]"
    assert_selector "main h1:focus"
  end

  test "a press of the mouse moves neither the focus nor the page, and neither does a card that is dropped" do
    rows = undoable_rows
    until_answered { find("##{rows.second} [data-command=undo-entry]").click }
    assert_nothing_focused

    visit activity_path
    find("main h1").click
    until_answered { execute_script("document.querySelector('##{rows.third} [data-command=undo-entry]').click()") }
    assert_nothing_focused
  end

  test "a form sent with no press takes the keys nowhere, whatever he pressed before" do
    rows = undoable_rows
    until_answered { enter_on "##{rows.second} [data-command=undo-entry]" }
    assert_selector "tr##{rows.second}:focus"

    let_go
    until_answered { execute_script("document.querySelector('##{rows.third} form').requestSubmit()") }
    assert_nothing_focused
  end

  test "a live refresh takes the keys nowhere after an answer that came as a stream, in a frame or as a refusal" do
    visit settings_agents_path
    fill_in "Nome do agente", with: "Codex no notebook"
    enter_on "[data-command=token-create]"
    assert_selector "[data-issued-token]"
    assert_refresh_moves_nothing

    visit settings_memory_path
    within("turbo-frame#memory_recall_test") { fill_in "Pergunta", with: "qual a cor preferida do gato do vizinho?" }
    enter_on "turbo-frame#memory_recall_test [type=submit]"
    assert_selector "[data-recall-none]"
    assert_refresh_moves_nothing

    visit new_task_path
    fill_in "Título", with: "Fechar o mês"
    fill_in "Prazo", with: "depois de amanhã"
    until_answered { enter_on "dialog[open] [type=submit]" }
    assert_selector "dialog[open] [aria-invalid=true]:focus"
    assert_refresh_moves_nothing
  end

  test "leaves the keys where the new page put them, and on another page where the browser does" do
    visit tasks_path
    enter_on "#shell-sidebar a[href='#{reviews_path}']"
    assert_selector "main h1", text: "Revisão"
    enter_on "#shell-sidebar a[href='#{reviews_path}']"
    assert_selector "[data-navigable-list-target~=item]:focus"

    enter_on "#shell-sidebar a[href='#{root_path}']"
    assert_selector "main h1", text: "Início"
    assert_focus_off "#shell-sidebar a"
  end

  test "Enter opens the item that has the focus, but presses no switch of a card that the page selected by itself" do
    visit tasks_path
    card = all("article[data-card]").last
    code = card["data-card"]
    execute_script("arguments[0].focus()", card)
    press :enter
    assert_current_path task_path(code)

    posts = posts_during do
      visit settings_extensions_path
      assert_selector "#extension-hindsight:focus"
      press :enter
      press "j"
      execute_script("document.querySelectorAll('[data-extension]:not(#extension-slack)').forEach((card) => card.remove()); document.dispatchEvent(new Event('turbo:morph'))")
      assert_selector "#extension-slack[data-selected]:focus"
      press :enter
    end
    assert_empty posts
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

    # The rows of Atividade whose act has a Desfazer, by id, newest first.
    def undoable_rows
      acting_as(:owner) { %w[ Forno Massa Vitrine ].each { Task.open(title: "Conferir: #{it}") } }
      visit activity_path
      all("main tr:has([data-command=undo-entry])").map { it[:id] }.tap { assert_operator it.size, :>=, 3 }
    end

    def posts_during
      sent = Queue.new
      counting = ->(*, payload) { sent << payload[:path] if payload[:method] != "GET" }
      ActiveSupport::Notifications.subscribed(counting, "process_action.action_controller") do
        yield
        # Whatever a second press sent is answered before this visit is.
        visit root_path
        assert_selector "main h1", text: "Início"
      end
      Array.new(sent.size) { sent.pop }
    end

    def hold_enter(repeats: false)
      page.driver.browser.execute_cdp("Input.dispatchKeyEvent", type: "keyDown", key: "Enter", code: "Enter", text: "\r", windowsVirtualKeyCode: 13, autoRepeat: repeats)
    end

    def assert_refresh_moves_nothing
      let_go
      until_refreshed { Event.broadcast_refresh }
      assert_nothing_focused
    end

    def let_go = execute_script("document.activeElement.blur()")

    # The helper waits for the page's own controllers, so the look comes after it.
    def assert_nothing_focused = assert_equal("BODY", focused("tagName"))

    def assert_focus_off(selector) = assert_not(focused("matches('#{selector}')"), "the keys are on #{selector}")

    def focused(question)
      page.evaluate_async_script("const done = arguments[arguments.length - 1]; setTimeout(() => done(document.activeElement.#{question}), 100)")
    end

    def press(key) = page.driver.browser.action.send_keys(key).perform

    def press_jump = find("#shell-sidebar button", text: "Ir para").click
end

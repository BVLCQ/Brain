require "application_system_test_case"

# The day by the keyboard alone (P10-02b; docs/reports/accessibility.md §6): what the walk found, each as he meets it. The keys act on what
# he sees and on the item he is at, a letter he types is text, and he comes back to where he was.
class DailyLoopTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "Outra coisa puts him in its box, so the first letters of his answer answer nothing" do
    visit question_path("ASK-0901")
    focus_page
    press "d"
    assert_selector "#question-free-answer:focus"

    page.active_element.send_keys "a banda, a do bairro"
    assert_field "question-free-answer", with: "a banda, a do bairro"
    assert_equal "aberta", questions(:empreiteiro).reload.status
  end

  test "under the open activity drawer the page's keys act on nothing, and closed it gives the focus back" do
    acting_as(:owner) { tasks(:forno).park }
    visit reviews_path(item: "ASK-0901")
    assert_selector "#review-ASK-0901:focus"
    posts = posts_during do
      press "`"
      assert_selector "#activity [role=tab][aria-selected=true]:focus"
      press "r"
      press "3"
      assert_no_selector "dialog[open]"
    end
    assert_empty posts
    assert_current_path reviews_path(item: "ASK-0901")

    press :escape
    assert_no_selector "#activity-toggle:checked", visible: :all
    assert_selector "#review-ASK-0901:focus"
  end

  test "the arrows pick an answer in Revisão, and r sends the one that is picked" do
    visit reviews_path(item: "ASK-0901")
    execute_script("document.querySelector('#review-answer-0').focus()")
    press :down
    assert_selector "#review-answer-1:focus:checked"

    press "r"
    assert_selector "dialog#gate-dialog[open]"
    until_read
    until_answered { press "a" }
    assert_equal "outra pessoa", questions(:empreiteiro).reload.answer
  end

  test "a form given up leads back to the filtered board it was opened from, at the same card" do
    visit tasks_path(vista: "lista")
    assert_selector "tr[data-card]:focus"
    press "j"
    code = page.active_element["data-card"]
    press "n"
    assert_selector "dialog[open] input[name='task[title]']:focus"

    press :escape
    assert_no_selector "dialog[open]"
    assert_current_path tasks_path(vista: "lista")
    assert_selector "tr[data-card='#{code}']:focus"
  end

  test "comes back to the card he opened, and not to the first of the board" do
    visit tasks_path
    assert_selector "article[data-card]:focus"
    press :right
    code = page.active_element["data-card"]
    assert_not_equal first("article[data-card]")["data-card"], code
    press :enter
    assert_current_path task_path(code)

    press "2"
    assert_current_path tasks_path
    assert_selector "article[data-card='#{code}']:focus"
  end

  test "what he goes on typing in Editar comes after the title that is there" do
    visit edit_task_path("TASK-0901")
    assert_selector "dialog[open] input[name='task[title]']:focus"
    title = tasks(:forno).title
    page.active_element.send_keys " hoje"
    assert_field "task[title]", with: "#{title} hoje"
  end

  test "a gate that asks for the reason opens in its box" do
    visit reviews_path(item: "PROP-0901")
    assert_selector "#review-PROP-0901:focus"
    press "x"
    assert_selector "dialog#gate-dialog[open] [data-gate-reason]:focus"
  end

  # The review's two: the mouse ticks the box of one item while another is open, and the letter that follows comes from inside the first.
  test "x from the box of another item judges no pair" do
    keep = acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    pair = "DUPE:#{keep.code}:TASK-0901"
    visit reviews_path(item: pair)
    assert_selector "li[data-review='#{pair}'][data-selected]"
    find("#batch-PROP-0902").click
    assert_no_difference -> { DuplicatePair.count } do
      assert_empty posts_during { press "x" }
    end

    execute_script("document.getElementById(arguments[0]).focus()", "review-#{pair}")
    assert_difference -> { DuplicatePair.count }, +1 do
      until_answered { press "x" }
    end
  end

  test "x and a from the box of another item reject and accept nothing" do
    visit reviews_path(item: "PROP-0901")
    assert_selector "#review-PROP-0901[data-selected]"
    find("#batch-PROP-0902").click
    assert_checked_field "codes[]", with: "PROP-0902"
    assert_empty presses_during { %w[ x a e ].each { press it } }
    assert_equal %w[ PROP-0902 ], evaluate_script("[...document.querySelectorAll('[name=\"codes[]\"]:checked')].map((it) => it.value)")

    press "j"
    assert_selector "[data-review]:focus"
  end

  test "Space presses the button he is at and ticks the box he is at, whatever item is selected" do
    visit reviews_path(item: "PROP-0902")
    assert_selector "#review-PROP-0902:focus"
    execute_script("document.querySelector('#review-PROP-0902 form button').focus()")
    name = evaluate_script("document.activeElement.textContent.trim()")
    assert_equal [ name ], presses_during { press :space }
    assert_no_checked_field "codes[]", with: "PROP-0902"

    visit reviews_path(item: "PROP-0901")
    assert_selector "#review-PROP-0901:focus"
    execute_script("document.querySelector('#batch-PROP-0902').focus()")
    press :space
    assert_checked_field "codes[]", with: "PROP-0902"
    press :space
    assert_no_checked_field "codes[]", with: "PROP-0902"
    assert_empty presses_during { press :enter }

    visit reviews_path(item: "PROP-0902")
    assert_selector "#review-PROP-0902:focus"
    execute_script("document.querySelector('#review-PROP-0902').insertAdjacentHTML('beforeend', '<input type=\"checkbox\" id=\"another-box\">')")
    execute_script("document.querySelector('#another-box').focus()")
    press :space
    assert_checked_field "another-box"
    assert_no_checked_field "codes[]", with: "PROP-0902"
  end

  test "the keys of the deliverable that is open are quiet on the link of another one" do
    project = deliverables(:precos).project
    visit "/planejamento/#{deliverables(:precos).code}"
    assert_selector "[data-deliverable-actions]"
    other = project.deliverables.where.not(id: deliverables(:precos).id).first
    enter = "document.querySelector(arguments[0]).focus()"
    execute_script(enter, "[data-deliverable='#{other.code}'] a")
    assert_empty presses_during { %w[ d e s ].each { press it } }

    execute_script(enter, "[data-deliverable='#{deliverables(:precos).code}'] a")
    assert_equal 1, presses_during { press "d" }.size
    execute_script(enter, "[data-project='#{project.code}'] a")
    assert_equal 1, presses_during { press "d" }.size, "the open project is where the open deliverable is"
  end

  test "✕ leads back as Cancelar does, and both still do once a save was refused" do
    visit tasks_path(vista: "lista")
    assert_selector "tr[data-card]:focus"
    { "✕" => "[data-dialog-target~=leave]", "Cancelar" => "[data-dialog-target~=dismiss]" }.each do |name, way|
      [ false, true ].each do |refused|
        press "n"
        assert_selector "dialog[open] input[name='task[title]']:focus"
        assert_page_settled
        if refused
          execute_script("document.querySelector('#form-dialog form').noValidate = true")
          until_answered { page.driver.browser.action.key_down(:control).send_keys(:enter).key_up(:control).perform }
          assert_selector "dialog[open] [aria-invalid=true]"
        end
        find("dialog[open] #{way}").click
        assert_no_selector "dialog[open]"
        assert_current_path tasks_path(vista: "lista"), wait: 5
        assert_selector "tr[data-card]"
      end
    end
  end

  test "the toast lies over the activity drawer, and there Ctrl+Z presses its Desfazer" do
    visit task_path("TASK-0901")
    focus_page
    until_answered { press "z" }
    assert_selector "#toasts button", text: "Desfazer"
    assert tasks(:forno).reload.parked?

    press "`"
    assert_selector "#activity [role=tab][aria-selected=true]:focus"
    assert_equal [ "Desfazer" ], presses_during { page.driver.browser.action.key_down(:control).send_keys("z").key_up(:control).perform }
  end

  test "a gate that scrolls opens on no field, not even the one of the reason" do
    page.current_window.resize_to(1440, 420)
    visit reviews_path(item: "PROP-0901")
    assert_selector "#review-PROP-0901:focus"
    press "x"
    assert_selector "dialog#gate-dialog[open] [data-gate-reason]", visible: :all
    until_read
    assert evaluate_script("(({ scrollHeight, clientHeight }) => scrollHeight > clientHeight)(document.querySelector('#gate-dialog .modal-box'))")
    assert_not evaluate_script("document.activeElement.matches('[data-gate-reason]')")
  ensure
    page.current_window.resize_to(*self.class::DESKTOP)
  end

  test "Enter on a project keeps the keys on it, so the next thing is a Tab away" do
    visit planning_path
    link = first("main a[href*='/planejamento/PROJ-']:not([aria-current])")
    path = URI(link[:href]).path
    enter_on "main a[href='#{path}']"
    assert_current_path path
    assert_selector "main a[href='#{path}'][aria-current]:focus"
  end

  test "Substituir acts on the open decision only while the keys are on it, where they start" do
    visit decision_path("DEC-0903")
    assert_not_equal "decision-row-DEC-0903", first("[data-decision]")[:id]
    assert_selector "#decision-row-DEC-0903:focus"
    press "k"
    assert_no_selector "#decision-row-DEC-0903:focus"
    execute_script("addEventListener('click', () => window.pressed = true)")
    press "s"
    assert_not evaluate_script("window.pressed")

    press "j"
    press "s"
    assert_selector "dialog[open] h2", text: "Substituir DEC-0903"
  end

  test "the board of opportunities is walked by the keys, and he comes back to the card he opened" do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    visit "/portfolio?aba=oportunidades"
    assert_selector "[data-stage=ideia]:focus"
    press :right
    assert_selector "[data-opportunity=OPP-0091]:focus"
    press :right
    assert_selector "[data-opportunity=OPP-0092]:focus"
    press :enter
    assert_current_path "/portfolio/OPP-0092"

    page.go_back
    assert_selector "[data-opportunity=OPP-0092]:focus"
  end

  private
    def focus_page
      find("main h1").click
    end

    def press(*keys) = page.driver.browser.action.send_keys(*keys).perform

    def enter_on(selector)
      find(selector)
      execute_script("document.querySelector(arguments[0]).focus()", selector)
      press :enter
    end

    # The name of every control that was pressed while the block ran. None of them acts.
    def presses_during
      execute_script(<<~JS)
        window.pressed = []
        window.note ??= addEventListener("click", (event) => {
          window.pressed.push(event.target.closest("a, button, input").textContent.trim())
          event.preventDefault()
          event.stopImmediatePropagation()
        }, true)
      JS
      yield
      evaluate_script("window.pressed")
    end

    # Every address the page posted to while the block ran.
    def posts_during
      execute_script(<<~JS)
        window.sent = []
        addEventListener("turbo:before-fetch-request", ({ detail }) => { if (detail.fetchOptions.method !== "GET") window.sent.push(detail.url.pathname) })
      JS
      yield
      evaluate_script("window.sent")
    end
end

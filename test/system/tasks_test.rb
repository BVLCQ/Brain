require "application_system_test_case"

# Whether a column sits inside the board's visible part. The scroll runs when the board connects, so the check retries
# until it lands.
module BoardViewAssertions
  private
    def assert_in_board_view(selector)
      page.document.synchronize do
        inside = page.evaluate_script(<<~JS)
          (() => {
            const board = document.querySelector("[data-board]").getBoundingClientRect()
            const column = document.querySelector(#{selector.to_json}).getBoundingClientRect()
            return column.left >= board.left - 1 && column.right <= board.right + 1
          })()
        JS
        raise Capybara::ExpectationNotMet, "#{selector} is off the board's visible part" unless inside
      end
    end
end

# Tarefas and a task's page in a real browser on the bakery (spec/04 §4, E-20, G-10; the owner's picks A of `tarefas`
# and A of `tarefa`, with the timeline of D): the KPI strip as filters, the five columns side by side, the list view,
# the keys that walk the board, a task's fields beside its provenance, sentence-case card titles (L-09) and axe in both
# themes.
class TasksTest < ApplicationSystemTestCase
  include DiskFixtures

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens from the sidebar with the five columns side by side, under the KPI strip" do
    within("aside") { click_link "Tarefas" }

    assert_selector "h1", text: "Tarefas"
    kpis, *columns = [ "[data-kpis]", *%w[ depois aberta fazendo aguardando fechada ].map { "[data-column=#{it}]" } ].map { find(it).rect }
    columns.each_cons(2) { |left, right| assert_operator left.x + left.width, :<=, right.x, "the columns sit side by side" }
    assert_operator kpis.y + kpis.height, :<=, columns.first.y
    assert_equal 1, columns.map(&:y).uniq.size
    within("[data-waiting]") { assert_text "Receber o orçamento do forno novo" }
  end

  # L-09: a card's title reads as written, in sentence case; uppercase is only for section labels (the column headers).
  test "writes card titles in sentence case and only the column labels in uppercase" do
    visit tasks_path

    titles = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-board] [data-card-title]")].map((title) => {
        const style = getComputedStyle(title)
        return { text: title.innerText, transform: style.textTransform, weight: style.fontWeight, size: style.fontSize }
      })
    JS
    assert_equal 5, titles.size
    titles.each do |title|
      assert_equal "none", title["transform"], "#{title["text"]} keeps its case"
      assert_equal [ "600", "14px" ], title.values_at("weight", "size"), "#{title["text"]} is a card title (ui-style.md §4)"
      assert_equal title["text"].upcase_first, title["text"]
      assert_not_equal title["text"].upcase, title["text"]
    end
    assert_includes titles.pluck("text"), "Conferir o forno a lenha"

    labels = page.evaluate_script(%([...document.querySelectorAll("[data-column-label]")].map((label) => getComputedStyle(label).textTransform)))
    assert_equal [ "uppercase" ] * 5, labels
    assert_equal "DEPOIS", find("[data-column=depois] [data-column-label] span", match: :first).text
  end

  test "adds a KPI card at each click and takes it out at the next, and the way back undoes the last one" do
    acting_as_owner { tasks(:forno).edit(status: "fazendo") }
    visit tasks_path

    find("[data-kpi=vencem]").click
    assert_selector "[data-kpi=vencem][data-chosen]"
    assert_current_path "/tarefas?filtro=vencem"
    assert_selector "[data-board] [data-card]", count: 1

    find("[data-kpi=fazendo]").click
    assert_selector "[data-kpi=fazendo][data-chosen]"
    assert_selector "[data-kpi][data-chosen]", count: 2
    assert_current_path "/tarefas?filtro=vencem,fazendo"
    assert_equal %w[ TASK-0908 TASK-0901 ], all("[data-board] [data-card]").map { it["data-card"] }, "the task both cards count shows once"
    assert_no_axe_violations

    go_back
    assert_selector "[data-kpi][data-chosen]", count: 1
    assert_selector "[data-kpi=vencem][data-chosen]"

    find("[data-kpi=vencem]").click
    assert_no_selector "[data-kpi][data-chosen]"
    assert_selector "[data-board] [data-card]", count: 5
  end

  test "chooses two KPI cards with the keys, which stay on the card just pressed" do
    visit tasks_path

    find("[data-kpi=atrasadas]").send_keys :enter
    assert_selector "[data-kpi=atrasadas][data-chosen]:focus"
    send_keys :tab, :tab, :tab, :enter
    assert_selector "[data-kpi=bloqueadas][data-chosen]:focus"
    assert_current_path "/tarefas?filtro=atrasadas,bloqueadas"
    send_keys :enter
    assert_no_selector "[data-kpi=bloqueadas][data-chosen]"
    assert_selector "[data-kpi=bloqueadas]:focus"
    assert_selector "[data-kpi=atrasadas][data-chosen]"
  end

  # The answers wait until the test lets them go, so a press before the page is one on any machine.
  test "counts each KPI card clicked before the page of the last one, and the way back is right" do
    visit tasks_path
    answers = hold_the_answers
    %w[ fazendo vencem atrasadas vencem bloqueadas ].each { find("[data-kpi=#{it}]").click }
    assert_no_selector "[data-kpi][data-chosen]"
    answers.close

    assert_chosen "atrasadas", "fazendo", "bloqueadas"
    assert_current_path "/tarefas?filtro=atrasadas,fazendo,bloqueadas"
    assert_equal "filtro=atrasadas,fazendo,bloqueadas", URI(current_url).query, "with its comma readable"

    go_back
    assert_chosen
    assert_current_path "/tarefas"
    assert_equal Task::Board::KPIS.map { "/tarefas?filtro=#{it}" }, all("[data-kpi]").map { it.native.dom_attribute("href") }
    go_forward
    assert_chosen "atrasadas", "fazendo", "bloqueadas"
    find("[data-kpi=fazendo]").click
    assert_chosen "atrasadas", "bloqueadas"
  end

  test "counts a KPI card clicked while the list is on its way, and stays in the list" do
    visit tasks_path
    answers = hold_the_answers
    click_on "Lista"
    find("[data-kpi=vencem]").click
    answers.close

    assert_chosen "vencem"
    assert_current_path "/tarefas?filtro=vencem&vista=lista"
  end

  test "stays on Tarefas when a KPI card is clicked while a task's page is on its way" do
    visit "/tarefas?filtro=vencem"
    answer = Queue.new
    just_before(Task::Page, :new) { answer.pop(timeout: 30) }
    find("[data-card=TASK-0901] a", match: :first).click
    find("[data-kpi=fazendo]").click

    assert_chosen "vencem", "fazendo"
    assert_current_path "/tarefas?filtro=vencem,fazendo"
  ensure
    answer&.close
  end

  test "counts a KPI card whose page is drawn under the mouse that is down on it" do
    visit tasks_path
    answers = hold_the_answers
    find("[data-kpi=vencem]").click
    mouse = page.driver.browser.action
    mouse.move_to(find("[data-kpi=fazendo]").native).click_and_hold.perform
    answers.close
    assert_chosen "vencem"
    mouse.release.perform

    assert_chosen "vencem", "fazendo"
  end

  test "opens the address on a KPI card in a tab of its own, with a page on its way too, and changes nothing here" do
    visit tasks_path
    answers = hold_the_answers
    find("[data-kpi=vencem]").click
    tabs = [ -> { find("[data-kpi=fazendo]").click(RUBY_PLATFORM.include?("darwin") ? :meta : :control) }, -> { middle_click find("[data-kpi=fazendo]") } ].map { window_opened_by(&it) }
    answers.close

    assert_chosen "vencem"
    assert_current_path "/tarefas?filtro=vencem"
    tabs.each do |tab|
      within_window(tab) { assert_current_path "/tarefas?filtro=fazendo" }
      tab.close
    end
  end

  test "leaves nothing of a KPI card whose page did not come" do
    visit tasks_path
    just_before(Task::Board, :new) { raise ActiveRecord::RecordNotFound }
    find("[data-kpi=vencem]").click
    assert_no_selector "[data-kpis]"

    go_back
    find("[data-kpi=fazendo]").click
    assert_chosen "fazendo"
    assert_current_path "/tarefas?filtro=fazendo"
  end

  test "counts each KPI card pressed with the keys before the page of the last one" do
    visit tasks_path
    answers = hold_the_answers
    find("[data-kpi=vencem]").send_keys :enter
    send_keys :tab, :enter
    answers.close

    assert_chosen "vencem", "fazendo"
    assert_selector "[data-kpi=fazendo]:focus"
  end

  test "keeps the keys on the KPI card he has gone on to when the page comes" do
    visit tasks_path
    answers = hold_the_answers
    find("[data-kpi=vencem]").send_keys :enter
    send_keys :tab
    answers.push true
    assert_chosen "vencem"
    assert_selector "[data-kpi=fazendo]:focus"

    # Taken out again, the page of before is shown at once, while its answer is on its way.
    send_keys [ :shift, :tab ], :enter
    assert_selector "html[data-turbo-preview]", visible: :all
    assert_selector "[data-kpi=vencem]:focus"
    send_keys :tab, :enter
    answers.close
    assert_chosen "fazendo"
    assert_selector "[data-kpi=fazendo]:focus"
  end

  # The key that comes as soon as the page is drawn, before any script of its own could wait: Enter there must not open a task of the board.
  test "has the keys on the KPI card from the moment the page is drawn" do
    visit tasks_path
    execute_script("addEventListener('turbo:render', () => { window.at = document.activeElement.id })")
    find("[data-kpi=vencem]").send_keys :enter

    assert_chosen "vencem"
    assert_equal "tasks-kpi-vencem", evaluate_script("window.at")
  end

  test "drags a card under two chosen KPIs and stays on them" do
    visit "/tarefas?filtro=atrasadas,vencem"

    find("[data-card=TASK-0901]").drag_to find("[data-column=fazendo]")

    assert_selector "[data-column=fazendo] [data-card=TASK-0901]"
    assert_current_path "/tarefas?filtro=atrasadas,vencem"
    assert_selector "[data-kpi][data-chosen]", count: 2
  end

  # P-29 (issue 442): the page's own colour under the mouse took the card's edge away.
  test "gives a number card a stronger edge and a shadow under the mouse and the keys, on its own white, in both themes" do
    %w[ light dark ].each do |scheme|
      emulate_color_scheme scheme
      visit tasks_path
      assert_page_settled
      find("h1").hover
      rest, ground = look_of("[data-kpi=abertas]"), page.evaluate_script("getComputedStyle(document.body).backgroundColor")

      find("[data-kpi=abertas]").hover
      under_the_mouse = look_of("[data-kpi=abertas]")
      find("h1").hover
      execute_script("document.querySelector('[data-kpi=abertas]').focus({ focusVisible: true })")

      [ under_the_mouse, look_of("[data-kpi=abertas]") ].each do |look|
        assert_equal rest["fill"], look["fill"], scheme
        assert_not_equal ground, look["fill"], scheme
        assert_not_equal rest["edge"], look["edge"], scheme
        assert_not_equal rest["shadow"], look["shadow"], scheme
      end

      visit root_path
      assert_page_settled
      find("h1").hover
      rest = look_of("[data-number=mine_open]")
      find("[data-number=mine_open]").hover
      look = look_of("[data-number=mine_open]")
      assert_equal rest["fill"], look["fill"], scheme
      assert_not_equal rest["shadow"], look["shadow"], scheme
    end
  end

  test "walks the columns with the arrows and the cards with j and k, and opens one with Enter" do
    acting_as_owner { Task.open(title: "Untar as assadeiras", due_on: "2026-12-20") }
    visit tasks_path

    assert_selector "[data-card=TASK-0905][data-selected]"
    send_keys :arrow_right
    assert_selector "[data-card=TASK-0901][data-selected]"
    assert_no_selector "[data-card=TASK-0905][data-selected]"
    send_keys "j"
    assert_selector "[data-card=TASK-0001][data-selected]"
    send_keys "k"
    assert_selector "[data-card=TASK-0901][data-selected]"
    send_keys :arrow_right, :arrow_right
    assert_selector "[data-card=TASK-0902][data-selected]"
    send_keys :enter

    assert_selector "h1", text: "TASK-0902 · Encomendar o forno novo"
  end

  test "leaves a board whose columns all fit without a shade" do
    visit tasks_path

    assert_selector "[data-board][data-more='']"
    assert_equal "none", find("[data-board]").evaluate_script("getComputedStyle(this).maskImage")
  end

  test "shows the same cards as a list, and the board again" do
    visit tasks_path

    within("[data-views]") { click_link "Lista" }
    assert_selector "[data-list] tr[data-card]", count: 5
    assert_no_selector "[data-board]"
    assert_current_path "/tarefas?vista=lista"
    send_keys "j"
    assert_selector "tr[data-card=TASK-0901][data-selected]"

    within("[data-views]") { click_link "Quadro" }
    assert_selector "[data-board] [data-card]", count: 5
  end

  test "keeps a task's fields and timeline on the left of its provenance and what it unblocks" do
    visit task_path("TASK-0903")

    fields, history, origin, unblocks = %w[ [data-fields] [data-history] [data-origin] [data-unblocks] ].map { find(it).rect }
    assert_operator fields.x + fields.width, :<=, origin.x, "the provenance sits right of the fields"
    assert_operator fields.y + fields.height, :<=, history.y
    assert_operator origin.y + origin.height, :<=, unblocks.y
    within("[data-fields]") { assert_selector ".text-sug-date", text: "qua 16/12 · sugerido" }

    find("[data-unblocks] [data-link=TASK-0902] a.link").click
    assert_selector "h1", text: "TASK-0902 · Encomendar o forno novo"
    click_link "← Tarefas"
    assert_selector "h1", text: "Tarefas"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the board, the list and a task's page in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit tasks_path
      assert_selector "[data-board] [data-card]", count: 5
      assert_no_axe_violations

      visit tasks_path(vista: "lista", filtro: "abertas")
      assert_selector "[data-list] tr[data-card]", count: 3
      assert_no_axe_violations

      visit task_path("TASK-0902")
      assert_selector "[data-blocked-by]"
      assert_no_axe_violations
    end
  end

  private
    def acting_as_owner(&)
      Current.set(presence: "owner", &)
    end

    # Every answer of Tarefas from now on waits for a push, or for the queue to close.
    def hold_the_answers
      Queue.new.tap do |answers|
        hold = -> { just_before(Task::Board, :new) { hold.call unless answers.closed?; answers.pop(timeout: 30) } }
        hold.call
      end
    end

    def assert_chosen(*keys)
      assert_selector "[data-kpi][data-chosen]", count: keys.size
      keys.each { assert_selector "[data-kpi=#{it}][data-chosen]" }
    end

    def middle_click(card)
      mouse = page.driver.browser.action
      mouse.move_to(card.native).pointer_down(:middle).pointer_up(:middle).perform
    end

    # Where it ends: read while the edge is on its way, on a slow machine, it is still the one at rest.
    def look_of(selector)
      find(selector).evaluate_script(<<~JS)
        (this.getAnimations().forEach((it) => it.finish()),
          (({ backgroundColor, borderTopColor, boxShadow }) => ({ fill: backgroundColor, edge: borderTopColor, shadow: boxShadow }))(getComputedStyle(this)))
      JS
    end
end

# Tarefas at a phone's width (E-21): the board scrolls sideways inside itself, nothing runs off the page, no keys; a
# task's page in one column.
class TasksMobileTest < MobileSystemTestCase
  include BoardViewAssertions

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "scrolls the board inside itself and stacks a task's page" do
    visit tasks_path

    board = find("[data-board]")
    assert_operator board.evaluate_script("this.scrollWidth"), :>, board.evaluate_script("this.clientWidth"), "the board scrolls sideways"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_no_selector "[data-selected]"
    assert_no_axe_violations

    visit task_path("TASK-0902")
    fields, origin = %w[ [data-fields] [data-origin] ].map { find(it).rect }
    assert_operator fields.y + fields.height, :<=, origin.y
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations
  end

  # The owner's pick A of `tarefas` is a board that runs sideways on a phone (E-21): it stays one, and says there is more (#396).
  test "shades the side of the board where there are more columns" do
    visit tasks_path

    at_phone_widths do
      assert_selector "[data-board][data-more='right']"
      assert_shaded "[data-board]"
      find("[data-board]").execute_script("this.scrollTo({ left: 200, behavior: 'instant' })")
      assert_selector "[data-board][data-more='left right']"
      find("[data-board]").execute_script("this.scrollTo({ left: this.scrollWidth, behavior: 'instant' })")
      assert_selector "[data-board][data-more='left']"
      find("[data-board]").execute_script("this.scrollTo({ left: 0, behavior: 'instant' })")
    end
  end

  # A live refresh morphs the page into the server's markup, which never says `data-more`.
  test "keeps the board's shade through a refresh of the page" do
    visit tasks_path

    at_phone_widths([ [ 390, 844 ] ]) do
      assert_selector "[data-board][data-more='right']"
      find("[data-board]").execute_script("this.samePage = true")
      tasks(:forno).update_columns(title: "Conferir o forno novo")
      page.execute_script("Turbo.visit(location.href, { action: 'replace' })")

      assert_text "Conferir o forno novo"
      assert find("[data-board]").evaluate_script("this.samePage === true"), "the page was morphed, not replaced"
      assert_selector "[data-board][data-more='right']"
    end
  end

  test "keeps who wrote a note and its day on one line at 360 px" do
    tasks(:forno).notes.create!(author: "import", body: "farinha" * 12)
    visit task_path("TASK-0901")
    assert_selector "[data-note-by]", text: "não consta quem"

    at_phone_widths([ [ 360, 800 ] ]) do
      heights = page.evaluate_script("[...document.querySelectorAll('[data-note-by]')].map((by) => by.offsetHeight)")
      assert_equal 2, heights.size
      assert_operator heights.max, :<=, 20, "one line of small text"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 360, "a long word stays in the card"
    end
  end

  # Issue #215: "TASK-" on one line and "0902" on the next. The chip is record_code's, so this holds on every page.
  test "keeps each code chip of the list on one line" do
    visit tasks_path(vista: "lista")
    assert_selector "[data-list] tr[data-card]", count: 5

    lines = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-list] .b-code")].map((chip) => {
        const range = document.createRange()
        range.selectNodeContents(chip)
        return [ chip.textContent, new Set([...range.getClientRects()].map((rect) => Math.round(rect.top))).size ]
      })
    JS
    assert_operator lines.size, :>=, 5
    lines.each { |code, count| assert_equal 1, count, "#{code} stays on one line" }
  end

  # Issue #215: a KPI's matches can all sit in a column right of the screen; the board opens on the first column that
  # has them, and the page itself stays where it was.
  test "opens a filtered board on the first column with matches" do
    visit tasks_path
    assert_equal 0, find("[data-board]").evaluate_script("this.scrollLeft"), "unfiltered, the board starts at its first column"

    find("[data-kpi=bloqueadas]").click
    assert_selector "[data-kpi=bloqueadas][data-chosen]"
    assert_selector "[data-board] [data-card]", count: 1
    assert_no_selector "[data-column=depois] [data-card], [data-column=aberta] [data-card], [data-column=fazendo] [data-card]"
    assert_selector "[data-column=aguardando] [data-card=TASK-0902]"

    assert_in_board_view "[data-column=aguardando]"
    chosen = find("[data-kpi][data-chosen]").rect
    assert_operator chosen.y, :>=, 0, "the chosen card stays on screen"
    assert_operator chosen.y + chosen.height, :<=, 844
    assert_equal 0, page.evaluate_script("window.scrollY"), "the page itself did not move"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
  end
end

# Between 900 and 1279 px (an iPad in landscape, whose Safari sends a Macintosh user agent) the board still scrolls
# sideways and the keys are on, so navigable_list loads and selects a column when the board connects (issue #228).
class TasksTabletTest < ApplicationSystemTestCase
  include BoardViewAssertions

  drive_at TABLET, :chrome_tablet

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens a filtered board on the first column with matches, with the keys on" do
    assert_operator page.evaluate_script("window.innerWidth"), :>=, 900, "the keys are on"
    assert_operator page.evaluate_script("window.innerWidth"), :<, 1280, "the board scrolls sideways"

    visit tasks_path
    assert_selector "[data-column=depois][data-current-column]"
    assert_equal 0, find("[data-board]").evaluate_script("this.scrollLeft"), "unfiltered, the board starts at its first column"

    find("[data-kpi=bloqueadas]").click
    assert_selector "[data-kpi=bloqueadas][data-chosen]"
    assert_selector "[data-column=aguardando][data-current-column] [data-card=TASK-0902][data-selected]"
    assert_no_selector "[data-column=depois][data-current-column]"

    assert_in_board_view "[data-column=aguardando]"
    assert_equal 0, page.evaluate_script("window.scrollY"), "the page itself did not move"

    send_keys :arrow_left
    assert_selector "[data-column=fazendo][data-current-column]"
    assert_in_board_view "[data-column=fazendo]"
  end
end

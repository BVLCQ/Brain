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

  test "filters by a KPI card and turns the filter off from the same card" do
    visit tasks_path

    find("[data-kpi=atrasadas]").click
    assert_selector "[data-filtered=atrasadas]", text: "Mostrando só: Minhas atrasadas"
    assert_selector "[data-board] [data-card]", count: 1
    assert_selector "[data-card=TASK-0908]"
    assert_current_path "/tarefas?filtro=atrasadas"

    find("[data-kpi=atrasadas]").click
    assert_no_selector "[data-filtered]"
    assert_selector "[data-board] [data-card]", count: 5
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
    assert_selector "[data-filtered=bloqueadas]"
    assert_selector "[data-board] [data-card]", count: 1
    assert_no_selector "[data-column=depois] [data-card], [data-column=aberta] [data-card], [data-column=fazendo] [data-card]"
    assert_selector "[data-column=aguardando] [data-card=TASK-0902]"

    assert_in_board_view "[data-column=aguardando]"
    alert = find("[data-filtered]").rect
    assert_operator alert.y, :>=, 0, "the filter's note stays on screen"
    assert_operator alert.y + alert.height, :<=, 844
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
    assert_selector "[data-filtered=bloqueadas]"
    assert_selector "[data-column=aguardando][data-current-column] [data-card=TASK-0902][data-selected]"
    assert_no_selector "[data-column=depois][data-current-column]"

    assert_in_board_view "[data-column=aguardando]"
    assert_equal 0, page.evaluate_script("window.scrollY"), "the page itself did not move"

    send_keys :arrow_left
    assert_selector "[data-column=fazendo][data-current-column]"
    assert_in_board_view "[data-column=fazendo]"
  end
end

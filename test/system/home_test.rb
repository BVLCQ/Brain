require "application_system_test_case"

# Início, the Cockpit, in a real browser on the bakery demo (spec/04 §4, E-08; the owner's pick A of `inicio`): Seu
# dia and Precisa de você on the left, the numbers, the week, wins and goals on the right; the brief's sections behind
# Mostrar tudo; an untrusted brief shown as text; the one-time Shift hint; axe in both themes.
class HomeTest < ApplicationSystemTestCase
  FIVE_SECTIONS = (1..5).map { "## Seção #{it}\n- TASK-090#{it} no item #{it}" }.join("\n\n")

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "lays the Cockpit out in two columns, the day and what needs the owner on the left" do
    brief, needs, numbers, goals = %w[ [data-brief] [data-needs] [data-numbers] [data-goals] ].map { find(it).rect }

    assert_operator brief.x + brief.width, :<=, numbers.x, "the numbers sit right of Seu dia"
    assert_operator brief.y + brief.height, :<=, needs.y, "Precisa de você comes under Seu dia"
    assert_operator numbers.y + numbers.height, :<=, goals.y
    assert_text "Hoje, seg 14/12. O que importa, o que espera você e como estão seus objetivos."
    assert_equal [ "Minhas abertas", "Minhas tarefas atrasadas", "Me devem" ], all("[data-numbers] .stat-title").map(&:text)
  end

  # His column is narrow beside the day: the strip scrolls sideways when its titles do not wrap, and the last number leaves it.
  test "shows the three numbers whole on a laptop, with wide letters too" do
    [ 1440, 1280, 1100, 1024 ].each do |width|
      current_window.resize_to(width, 900)
      assert_equal width, evaluate_script("innerWidth")
      [ "normal", "0.12em" ].each do |spacing|
        room, needed, short, lines = evaluate_script(<<~JS, spacing)
          ((spacing) => {
            const letters = new CSSStyleSheet(), strip = document.querySelector("[data-numbers] .stats")
            letters.replaceSync(`* { letter-spacing: ${spacing} !important; transition: none !important }`)
            document.adoptedStyleSheets.push(letters)
            const edge = strip.getBoundingClientRect().right
            const short = [...strip.querySelectorAll(".stat-title, .stat-value")].filter((part) => {
              const words = document.createRange()
              words.selectNodeContents(part)
              return words.getBoundingClientRect().right > edge
            }).map((part) => part.textContent)
            const lines = new Set([...strip.querySelectorAll(".stat-value")].map((part) => Math.round(part.getBoundingClientRect().top))).size
            const found = [ strip.clientWidth, strip.scrollWidth, short, lines ]
            document.adoptedStyleSheets.pop()
            return found
          })(arguments[0])
        JS
        assert_equal [], short, "#{width} px, letters #{spacing}"
        assert_operator needed, :<=, room, "#{width} px, letters #{spacing}"
        assert_equal 1, lines, "#{width} px, letters #{spacing}: the numbers on one line, under titles of one line or of three"
      end
    end
  ensure
    current_window.resize_to(*self.class::DESKTOP)
  end

  test "keeps what is blocked inside the card of the next days, on a laptop too" do
    acting_as(:owner) { Task.open(title: "Assar a fornada da feira", due_on: "2026-12-16", blocked_by: "TASK-0901") }
    visit root_path

    [ 1440, 1280, 1024 ].each do |width|
      current_window.resize_to(width, 900)
      assert_equal width, evaluate_script("innerWidth")
      list, badge = find("[data-agenda] ul").rect, find("[data-agenda] .badge", text: "bloqueada", match: :first).rect

      assert_operator badge.x + badge.width, :<=, list.x + list.width + 1, "#{width} px"
    end
  ensure
    current_window.resize_to(*self.class::DESKTOP)
  end

  test "opens the first item of Precisa de você in full with its decision, and the others in one line each with theirs" do
    within "[data-needs]" do
      assert_selector "article[data-expanded]", count: 1, text: proposals(:reestimar_forno_novo).summary
      within("article[data-expanded]") { assert_text "Se aceitar:" }
      assert_selector "li[data-need]", count: ReviewQueue.new.top(5).size - 1
      within("article[data-expanded]") do
        assert_button "Aceitar"
        assert_button "Rejeitar"
      end
      within("li[data-need=PROP-0904]") do
        assert_no_button "Aceitar"
        assert_link "Ver conteúdo"
      end
    end
  end

  test "shows three sections of the brief and the others behind Mostrar tudo" do
    write_brief("Abertura do dia.\n\n#{FIVE_SECTIONS}")
    visit root_path

    within "[data-brief]" do
      assert_text "Abertura do dia."
      assert_equal [ "SEÇÃO 1", "SEÇÃO 2", "SEÇÃO 3" ], all("h3").map(&:text)

      find("summary", text: "Mostrar tudo · 5 seções").click
      assert_equal [ "SEÇÃO 1", "SEÇÃO 2", "SEÇÃO 3", "SEÇÃO 4", "SEÇÃO 5" ], all("h3").map(&:text)
      assert_selector "a.b-code[href='/tarefas/TASK-0905']", text: "TASK-0905"

      find("summary", text: "Mostrar menos").click
      assert_equal 3, all("h3").size
    end
  end

  test "shows an untrusted brief as text, and a line with a code span left open as the agent wrote it" do
    write_brief(file_fixture("agent_text/untrusted.md").read + file_fixture("agent_text/malformed.md").read)
    visit root_path

    within "[data-brief]" do
      assert_text "<script>alert(\"brief\")</script> Bom dia, <b>equipe</b>"
      assert_text "`TASK-0908 sem fechar o código"
      assert_selector "a.b-code[href='/tarefas/TASK-0908']", minimum: 1
      assert_no_selector "a", text: "TASK-9999"
    end
    assert_equal 0, page.evaluate_script("document.querySelectorAll('[data-brief] script, [data-brief] img, [data-brief] iframe').length")
  end

  test "shows the Shift hint once, until the owner dismisses it" do
    within("[data-shift-hint]") { click_button "Entendi" }
    assert_no_selector "[data-shift-hint]", visible: true

    visit root_path
    assert_selector "h1", text: "Início"
    assert_no_selector "[data-shift-hint]", visible: true
  end

  test "retires the Shift hint once the owner holds Shift, without moving the page" do
    assert_selector "[data-shift-hint]", visible: true, text: "Segure Shift para ver os atalhos."
    find("main h1").click
    before = find("[data-brief]").rect

    page.driver.browser.action.key_down(:shift).perform
    assert_selector ".b-keycap", minimum: 1
    assert_equal before, find("[data-brief]").rect
    page.driver.browser.action.key_up(:shift).perform

    visit root_path
    assert_selector "h1", text: "Início"
    assert_no_selector "[data-shift-hint]", visible: true
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA with the whole brief open in the #{scheme} theme" do
      write_brief("Abertura do dia.\n\n#{FIVE_SECTIONS}")
      emulate_color_scheme(scheme)
      visit root_path

      find("summary", text: "Mostrar tudo").click
      assert_selector "[data-brief] h3", count: 5
      assert_no_axe_violations
    end
  end

  private
    def write_brief(body)
      Current.set(presence: "agent", actor_name: "claude-code") { Narrative.write(kind: "brief", body:, prov: "observado") }
    end
end

# Início at a phone's width (E-21): one column, Seu dia first, no Shift hint (there are no keys).
class HomeMobileTest < MobileSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "stacks the Cockpit in one column with no Shift hint" do
    brief, needs, numbers = %w[ [data-brief] [data-needs] [data-numbers] ].map { find(it).rect }

    assert_operator brief.y + brief.height, :<=, needs.y
    assert_operator needs.y + needs.height, :<=, numbers.y
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_no_selector "[data-shift-hint]", visible: true
    assert_no_axe_violations
  end
end

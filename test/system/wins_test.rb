require "application_system_test_case"

# Conquistas in a real browser on the bakery (spec/04 §4, K-03; the owner's pick D of `conquistas`): one week at a time
# with the pager, each win's result and impact, and what else the week brought beside them; axe in both themes.
class WinsTest < ApplicationSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "walks week by week from the newest win's week, never past this week" do
    within("aside") { click_link "Conquistas" }

    assert_selector "[data-week='2026-W50']", text: "Semana passada · 07/12 a 13/12"
    wins, also = [ find("article[data-win=WIN-0901]"), find("[data-week-also]") ].map(&:rect)
    assert_operator wins.x + wins.width, :<=, also.x, "what else the week brought sits beside the wins"

    click_link "‹ Anterior"
    assert_selector "[data-week='2026-W49']", text: "Semana de 30/11 a 06/12"
    assert_selector "[data-week-empty]", text: "Nenhuma conquista nesta semana."
    within("[data-week-also]") { assert_selector "li[data-code=DEC-0901]" }

    click_link "Próxima ›"
    assert_selector "[data-week='2026-W50']"
    click_link "Próxima ›"
    assert_selector "[data-week='2026-W51']", text: "Esta semana · 14/12 a 20/12"
    assert_no_link "Próxima ›"
  end

  test "opens a win's week from its code, the win marked" do
    visit win_path("WIN-0901")

    assert_selector "article[data-win=WIN-0901][aria-current=true].border-primary"
    within("article[data-win=WIN-0901]") do
      assert_text "Estoque do moinho para o mês inteiro"
      assert_text "Nenhum dia sem pão na semana do Natal"
    end
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Conquistas in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit win_path("WIN-0901")

      assert_selector "article[data-win]", count: 2
      assert_no_axe_violations
    end
  end
end

class WinsMobileTest < MobileSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  # The pager's last control was past the edge, and one scrolled to it inside the pager (#396).
  test "keeps the week and both ways of the pager inside the screen" do
    [ wins_path, wins_path(semana: "2026-W49"), wins_path(semana: "2026-W40") ].each do |path|
      visit path
      assert_selector "nav[aria-label=Semanas] [data-week]"
      assert_controls_in_reach "nav[aria-label=Semanas]"
      assert_text_fits "nav[aria-label=Semanas]", "main"
      with_wide_letters { assert_text_fits "nav[aria-label=Semanas]", "main" }
    end

    click_link "‹ Anterior"
    assert_current_path wins_path(semana: "2026-W39")
  end

  test "stacks the week's wins over what else it brought, with nothing off the side" do
    visit wins_path

    wins, also = [ find("article[data-win=WIN-0901]"), find("[data-week-also]") ].map(&:rect)
    assert_operator wins.y + wins.height, :<=, also.y
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations
  end
end

require "application_system_test_case"

# Linha do tempo in a real browser on the bakery (spec/04 §4, K-03; the owner's pick D of `linha`, with his change):
# the days beside the filters' column, the filters narrowing from the top down, the people filter offering only
# people with an item under the filters above it; axe in both themes.
class TimelineTest < ApplicationSystemTestCase
  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "filters by kind, then person, the person filter offering only who has items left" do
    within("aside") { click_link "Linha do tempo" }

    filters, days = [ find("nav[aria-label=Filtros]"), find("[data-day='2026-12-12']") ].map(&:rect)
    assert_operator filters.x + filters.width, :<=, days.x, "the filters sit left of the days"
    assert_selector "[data-count]", text: "9 eventos"
    within("[data-facet=person]") do
      assert_link "Você (demo)"
      assert_no_link "Sônia-demo"
    end

    within("[data-facet=kind]") { click_link "Reuniões" }
    assert_selector "[data-count]", text: "1 evento com esses filtros"
    within("[data-facet=person]") do
      assert_equal [ "Todas", "Caio-demo", "Marina-demo" ], all("a").map { it.find("span", match: :first).text }
      click_link "Marina-demo"
    end
    assert_selector "[data-facet=person] a.menu-active", text: "Marina-demo"
    assert_selector "[data-item]", count: 1

    within("[data-facet=kind]") { click_link "Decisões" }
    assert_selector "[data-count]", text: "1 evento com esses filtros"
    assert_selector "[data-item=DEC-0901]"

    click_link "Limpar filtros"
    assert_selector "[data-count]", text: "9 eventos"
    assert_current_path "/linha-do-tempo"
  end

  test "walks the items with j and opens one with Enter" do
    visit timeline_path

    send_keys "j", "j"
    assert_selector "[data-item=DEC-0902][data-selected]"
    send_keys :enter

    assert_current_path "/decisoes/DEC-0902"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Linha do tempo with a filter on in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit timeline_path(tipo: "decision")

      assert_selector "[data-facet=kind] a.menu-active"
      assert_no_axe_violations
    end
  end
end

class TimelineMobileTest < MobileSystemTestCase
  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "puts the filters over the days with nothing off the side" do
    visit timeline_path

    filters, days = [ find("nav[aria-label=Filtros]"), find("[data-day='2026-12-12']") ].map(&:rect)
    assert_operator filters.y + filters.height, :<=, days.y
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations
  end
end

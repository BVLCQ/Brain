require "application_system_test_case"

# Decisões in a real browser on the bakery (spec/04 §4, K-03; the owner's pick C of `decisoes`): the list beside the
# open decision, a superseded one struck through and pointing to what replaced it; axe in both themes.
class DecisionsTest < ApplicationSystemTestCase
  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens a decision from the list beside it, the superseded one struck through" do
    within("aside") { click_link "Decisões" }

    list, detail = [ find("ul[aria-label='Decisões, as mais novas primeiro']"), find("[data-decision-detail]") ].map(&:rect)
    assert_operator list.x + list.width, :<=, detail.x, "the open decision sits right of the list"
    within("[data-decision-detail]") { assert_selector "h2", text: "Usar um forno misto, a lenha e a gás" }

    struck = find("[data-decision=DEC-0901] a", text: "Manter o forno a lenha na reforma")
    assert_includes struck.style("text-decoration-line")["text-decoration-line"], "line-through"
    struck.click

    assert_current_path "/decisoes/DEC-0901"
    within("[data-decision-detail=DEC-0901]") do
      assert_includes find("h2").style("text-decoration-line")["text-decoration-line"], "line-through"
      assert_text "motivo: o forno misto mantém a lenha e corta o gasto com gás"
      click_link "→ DEC-0902 Usar um forno misto, a lenha e a gás"
    end
    assert_current_path "/decisoes/DEC-0902"
  end

  test "walks the decisions with j and opens one with Enter" do
    visit decisions_path

    send_keys "j", "j"
    assert_selector "[data-decision=DEC-0901][data-selected]"
    send_keys :enter

    assert_current_path "/decisoes/DEC-0901"
    assert_selector "[data-decision-detail=DEC-0901]"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Decisões with a superseded decision open in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit decision_path("DEC-0901")

      assert_selector "[data-decision-detail=DEC-0901]"
      assert_no_axe_violations
    end
  end
end

class DecisionsMobileTest < MobileSystemTestCase
  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "stacks the list over the open decision with nothing off the side" do
    visit decisions_path

    list, detail = [ find("ul[aria-label='Decisões, as mais novas primeiro']"), find("[data-decision-detail]") ].map(&:rect)
    assert_operator list.y + list.height, :<=, detail.y
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations
  end
end

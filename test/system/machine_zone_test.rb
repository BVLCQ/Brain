require "application_system_test_case"

# The guard of MachineZone (issue #214): a page shows the day and the clock in the machine's zone (B-14), and the
# suite pins it to the fixtures' zone for the test and for Capybara's server alike. At 02:30 UTC on Tuesday 15/12 it
# is still Monday 14/12, 23:30, in the fixtures' zone. A page that missed the pin shows Tuesday in UTC (the CI
# runner) and at UTC+14, and loses the brief written "today".
class MachineZoneTest < ApplicationSystemTestCase
  setup { travel_to Time.utc(2026, 12, 15, 2, 30) }

  test "shows the fixtures' day and clock half an hour before their midnight, whatever the machine's zone" do
    Current.set(presence: "agent", actor_name: "claude-code") do
      Narrative.write(kind: "brief", body: "## Abertura\n- Forno aceso", prov: "observado")
    end

    visit dev_session_path

    assert_text "Hoje, seg 14/12. O que importa, o que espera você e como estão seus objetivos."
    within("[data-brief]") do
      assert_text "Resumo de hoje, 23:30"
      assert_text "Forno aceso"
    end
    assert_equal "-03:00", Current.time.formatted_offset, "the test reads the same zone as the page"
  end
end

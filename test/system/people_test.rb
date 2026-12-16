require "application_system_test_case"

# Pessoas and a person's page in a real browser on the bakery (spec/04 §4, K-03; the owner's picks C of `pessoas` and
# D of `pessoa`): everyone by relation, the keys that walk them, and a person's card held on the left beside what is
# owed each way and the decisions made together; axe in both themes.
class PeopleTest < ApplicationSystemTestCase
  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "groups the people by relation and opens a person from the sidebar's Pessoas" do
    within("aside") { click_link "Pessoas" }

    assert_selector "h1", text: "Pessoas"
    assert_equal [ "SÓCIOS · 1", "EQUIPE · 1", "OUTROS · 2" ], all("main h2").map(&:text)
    within("[data-person=caio-demo]") { assert_link "TASK-0903", href: "/tarefas/TASK-0903" }

    click_link "Marina-demo"
    assert_selector "h1", text: "Marina-demo"
    assert_current_path "/pessoas/marina-demo"
  end

  test "walks the people with j and k, and opens one with Enter" do
    visit people_path

    assert_selector "[data-person=marina-demo][data-selected]"
    send_keys "j"
    assert_selector "[data-person=heitor-demo][data-selected]"
    send_keys "j", "k"
    assert_selector "[data-person=heitor-demo][data-selected]"
    send_keys :enter

    assert_selector "h1", text: "Heitor-demo"
  end

  test "keeps the person's card on the left of what is owed each way and the decisions made together" do
    visit person_path("marina-demo")

    profile, where, owes_me, i_owe, decisions = %w[ [data-profile] [data-where] [data-owes-me] [data-i-owe] [data-decisions] ].map { find(it).rect }
    assert_operator profile.x + profile.width, :<=, where.x, "the card sits left of the rest"
    assert_operator owes_me.x + owes_me.width, :<=, i_owe.x, "Me deve and Eu devo side by side"
    assert_operator where.y + where.height, :<=, owes_me.y
    assert_operator i_owe.y + i_owe.height, :<=, decisions.y

    within("[data-i-owe]") { assert_selector ".text-error", text: "venceu há 2 dias" }
    within("[data-decisions]") { assert_text "Manter o forno a lenha na reforma (substituída)" }

    click_link "← Pessoas"
    assert_selector "h1", text: "Pessoas"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Pessoas and a person's page in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit people_path
      assert_selector "[data-person]", count: 4
      assert_no_axe_violations

      visit person_path("marina-demo")
      assert_selector "[data-profile]"
      assert_no_axe_violations
    end
  end
end

# Pessoas at a phone's width (E-21): one column, the card above the rest, nothing off the side, no keys.
class PeopleMobileTest < MobileSystemTestCase
  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "stacks a person's page in one column, the card first" do
    visit person_path("marina-demo")

    profile, where = %w[ [data-profile] [data-where] ].map { find(it).rect }
    assert_operator profile.y + profile.height, :<=, where.y
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_no_axe_violations

    visit people_path
    assert_no_selector "[data-selected]"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
  end
end

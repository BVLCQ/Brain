require "application_system_test_case"

# Pronto in a real browser (spec/08 §4, P8-04k): the summary follows a job of a step to its end by itself, and a step changed in
# another tab; its third thing to do is one the screen has.
class SetupSummarySystemTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "follows a job to its end, and what he changes elsewhere, with nothing pressed" do
    run = acting_as(:owner) { Setup::MachineCheck.start }
    visit "/configuracao/pronto"
    assert_selector "[data-summary=maquina][data-state=under_way]"
    assert_selector "[data-following='#{run.code}'] turbo-cable-stream-source[connected]", visible: :all
    until_refreshed { run.execute_now }
    assert_no_selector "[data-following]", visible: :all
    assert_no_selector "[data-summary=maquina][data-state=under_way]"

    until_refreshed { acting_as(:owner) { Setup::Skip.new(Setup.new.find("sobre")).open } }
    assert_selector "[data-summary=sobre][data-state=skipped]", text: "pulado, é a tarefa"
  end

  test "opens the Brain by its key, and names Shift where there are keys" do
    visit "/configuracao/pronto"
    assert_selector "[data-first-steps] a", text: "Segure Shift"
    assert_no_selector "[data-first-steps] a", text: "Abra o Início"

    acting_as(:owner) { Preference.current.set_letter_keys(false) }
    visit current_path
    assert_selector "[data-first-steps] a", text: "Abra o Início"
    assert_no_selector "[data-first-steps] a", text: "Segure Shift"
    acting_as(:owner) { Preference.current.set_letter_keys(true) }
    visit current_path
    assert_no_axe_violations
    find("main h1").click
    page.driver.browser.action.key_down(:control).send_keys(:enter).key_up(:control).perform
    assert_selector "h1", text: "Início"
    page.go_back
    assert_selector "h1", text: "Pronto"
  end
end

class SetupSummaryMobileTest < MobileSystemTestCase
  test "names Início in place of Shift on a phone" do
    visit dev_session_path
    visit "/configuracao/pronto"
    assert_selector "[data-first-steps] a", text: "Abra o Início"
    assert_no_selector "[data-first-steps] a", text: "Segure Shift"
    assert_selector "[data-first-steps] li", count: 3
    assert_no_axe_violations
  end
end

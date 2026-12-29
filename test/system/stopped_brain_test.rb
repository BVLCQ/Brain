require "application_system_test_case"

# "O Brain está parado", with the press that starts Brain (B-19, P8-03b). The test's browser knows no such address, so the
# press goes nowhere, as for whoever refuses the browser's question: the page must go on asking for Brain.
class StoppedBrainTest < ApplicationSystemTestCase
  test "Enter presses Ligar o Brain, and the page still asks for Brain by itself afterwards" do
    @health_machine.start_address = "brain-abcdefghijkl"
    visit offline_path
    assert_selector "a[href='brain-abcdefghijkl:']:focus", text: "Ligar o Brain"
    page.execute_script("document.querySelector('main a').addEventListener('click', () => sessionStorage.setItem('pressed', performance.timeOrigin))")

    page.driver.browser.action.send_keys(:enter).perform

    pressed = page.evaluate_script("sessionStorage.getItem('pressed')")
    assert pressed, "Enter pressed nothing"
    assert_equal offline_path, current_path
    Timeout.timeout(20) { sleep 0.5 until page.evaluate_script("String(performance.timeOrigin)") != pressed }
    assert_selector "a:focus", text: "Ligar o Brain"
  end
end

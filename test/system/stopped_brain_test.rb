require "application_system_test_case"

# "O Brain está parado", with the press that starts Brain (B-19, P8-03b). The press must not take the page away, or end its asking for
# Brain, which the server counts. As it is pressed, the address turns into one of Brain's own: a program's, handed to Chrome on Linux,
# twice left the driver with no answer for the rest of the test. That the real one starts Brain is the clean-install jobs' to prove.
class StoppedBrainTest < ApplicationSystemTestCase
  test "Enter presses Ligar o Brain, and the page still asks for Brain by itself afterwards" do
    @health_machine.start_address = "hcp"
    visit offline_path
    assert_selector "a[href='hcp:']:focus", text: "Ligar o Brain"
    page.execute_script("document.querySelector('main a').addEventListener('click', (event) => { event.currentTarget.href = '/up'; document.title = 'Pressed' })")

    asked = Queue.new
    # The page's own visits: the service worker fetches it too, to keep it.
    counting = ->(*, payload) { asked << true if payload[:controller] == "OfflineController" && payload[:headers]["Sec-Fetch-Mode"] == "navigate" }
    ActiveSupport::Notifications.subscribed(counting, "process_action.action_controller") do
      page.driver.browser.action.send_keys(:enter).perform
      assert_title "Pressed"
      assert asked.pop(timeout: 30), "the page asked for Brain no more"
    end

    assert_no_title "Pressed"
    assert_current_path offline_path
    assert_selector "a:focus", text: "Ligar o Brain"
  end
end

require "application_system_test_case"

# What a test that measures a page at a phone's widths leaves to the ones after it.
class TextFitSystemTest < ApplicationSystemTestCase
  include TextFit

  test "lets the window go once it has measured, so that a resize changes the page again" do
    visit dev_session_path
    at_phone_widths { }
    assert_equal self.class::DESKTOP, page.evaluate_script("[ outerWidth, outerHeight ]")

    current_window.resize_to(800, 700)
    assert_equal [ 800, 700 ], page.evaluate_script("[ outerWidth, outerHeight ]")
  ensure
    current_window.resize_to(*self.class::DESKTOP)
  end
end

class TextFitMobileTest < MobileSystemTestCase
  test "gives a phone its own screen back once it has measured" do
    visit dev_session_path
    at_phone_widths(360 => 780) { }
    assert_equal self.class::MOBILE, page.evaluate_script("[ innerWidth, innerHeight ]")
  end
end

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

  # The measure itself: a check that finds nothing in any page would hold every one of them. The box is as wide as nine of
  # its own letters, so that `segunda-` fits it in any font, CI's wide one too, and neither whole word does.
  test "finds a word split across lines, and lets one break at its hyphen" do
    visit dev_session_path
    put = ->(word) { execute_script("document.querySelector('main').innerHTML = `<p id='probe' style='width: 9ch; overflow-wrap: anywhere'>${arguments[0]}</p>`", word) }

    put.call("segunda-feira")
    assert_text_fits "#probe", "main", widths: { 360 => 780 }

    put.call("Desenvolvimento")
    error = assert_raises(Minitest::Assertion) { assert_text_fits "#probe", "main", widths: { 360 => 780 } }
    assert_match "a word is split across lines", error.message
    assert_match "Desenvolvimento", error.message
  end

  # The actions go under a title they would squeeze, and the clock alone stays beside it.
  test "gives a page's title its room before its actions, and splits no word of it" do
    visit dev_session_path
    tasks(:vitrine).update_columns(title: "Pedir três orçamentos de exaustão")
    visit task_path(tasks(:vitrine))
    assert_text_fits "main header h1", "main header"
    assert_selector "main header", text: "Reabrir"

    visit root_path
    title, clock = evaluate_script("[ 'h1', 'button[data-activity-target=opener]' ].map((it) => document.querySelector(`main header ${it}`).getBoundingClientRect().top)")
    assert_in_delta title, clock, 24
  end
end

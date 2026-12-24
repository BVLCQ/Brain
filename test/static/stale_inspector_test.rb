require "test_helper"
require_relative "../support/stale_inspector"

# The harness knows ChromeDriver's stale node by its message (test/support/stale_inspector.rb): main's run of
# `9e1096c7` lost a settled page's test to it, raised as an unknown error that Capybara treats as fatal.
class StaleInspectorNodeTest < ActiveSupport::TestCase
  STALE = 'unhandled inspector error: {"code":-32000,"message":"Node with given id does not belong to the document"}'
  MESSAGE = %({"code":-32000,"message":"Node with given id does not belong to the document"})

  test "raises ChromeDriver's stale node as a stale element, the error Capybara queries again on" do
    raised = assert_raises(Selenium::WebDriver::Error::StaleElementReferenceError) { unknown(STALE) }

    assert_includes Capybara::Selenium::Driver.new(nil, browser: :chrome).invalid_element_errors, raised.class
  end

  test "raises any other unknown error as before, and nothing for an answer that is not an error" do
    assert_raises(Selenium::WebDriver::Error::UnknownError) { unknown("unhandled inspector error: something else") }
    assert_raises(Selenium::WebDriver::Error::UnknownError) { unknown("session deleted because of page crash") }
    assert_raises(Selenium::WebDriver::Error::NoSuchElementError) { unknown("no such element", error: "no such element") }
    # An answer that is not an error keeps the sentence in its payload and raises nothing.
    assert_nil Selenium::WebDriver::Remote::Response.new(200, "value" => { "message" => MESSAGE }).error
  end

  test "is read by the system tests, which are the only ones that meet the driver" do
    source = Rails.root.join("test/application_system_test_case.rb").read

    assert_includes source, %q(require_relative "support/stale_inspector")
  end

  private
    def unknown(message, error: "unknown error")
      Selenium::WebDriver::Remote::Response.new(500, "value" => { "error" => error, "message" => message, "stacktrace" => "RemoteDebugger.stack {}" })
    end
end

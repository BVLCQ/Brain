require "selenium-webdriver"

# ChromeDriver's stale node, in the form an inspector call answers it. When a refresh morphs the body between a find and
# the next call on what it found (#40, #45), ChromeDriver says "unhandled inspector error: Node with given id does not
# belong to the document". It is the condition of StaleElementReferenceError, which Capybara treats as "query again";
# but Selenium raises it as UnknownError, which Capybara treats as fatal, and a settled page's test dies at a quarter of a
# second (main's run of `9e1096c7`, SettingsWritesBSystemTest). Raise it as what it is.
#
# By the message, since the driver gives no code of its own: only that one sentence is read as a stale node, and every
# other unknown error is raised as before. Remove once Selenium or Capybara maps it.
module StaleInspectorNode
  STALE = "Node with given id does not belong to the document"
  private_constant :STALE

  def error
    found = super
    return found unless found.is_a?(Selenium::WebDriver::Error::UnknownError) && found.message.include?(STALE)

    Selenium::WebDriver::Error::StaleElementReferenceError.new(found.message).tap do |stale|
      stale.set_backtrace(found.backtrace) if found.backtrace
    end
  end
end

Selenium::WebDriver::Remote::Response.prepend(StaleInspectorNode)

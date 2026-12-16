require "test_helper"
require "capybara/selenium/driver"
require_relative "support/axe_assertions"

# Chrome rejects Storage.clearDataForOrigin with the "*" origin, which Capybara 3.40's
# ChromeDriver#reset! sends after every system test (teamcapybara/capybara#2865).
# Ported from Fizzy's test/application_system_test_case.rb; remove once Capybara ships the fix.
module ChromeResetWithoutWildcardOrigin
  private
    def execute_cdp(cmd, params = {})
      if cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"
        super("Network.clearBrowserCookies")
        if params[:storageTypes].to_s.include?("local_storage")
          app_server_origins.each { |origin| super(cmd, origin: origin, storageTypes: "local_storage") }
        end
      else
        super
      end
    end

    def app_server_origins
      port = Capybara.current_session.server&.port
      port ? [ "http://127.0.0.1:#{port}", "http://localhost:#{port}" ] : []
    end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  browser_options = Selenium::WebDriver::Chrome::Options.new.tap do |opts|
    opts.add_argument("--window-size=1440,900")
    opts.add_argument("--disable-extensions")
    opts.add_argument("--disable-renderer-backgrounding")
    opts.add_argument("--disable-backgrounding-occluded-windows")
    opts.add_argument("--deny-permission-prompts")
    opts.add_argument("--enable-automation")

    # The CI job container (A-12) runs as uid 1000 with every capability dropped, a small /dev/shm and Debian's
    # Chromium instead of Chrome, whose paths the image names. A developer's machine sets none of this.
    if ENV["CI"]
      opts.add_argument("--no-sandbox")
      opts.add_argument("--disable-dev-shm-usage")
      opts.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"].present?
    end
  end

  if ENV["CI"] && ENV["CHROMEDRIVER_PATH"].present?
    Selenium::WebDriver::Chrome::Service.driver_path = ENV["CHROMEDRIVER_PATH"]
  end

  Capybara.register_driver :chrome_headless do |app|
    headless_options = browser_options.dup
    headless_options.add_argument("--headless=new")
    Capybara::Selenium::Driver.new(app, browser: :chrome, options: headless_options)
  end

  Capybara.register_driver :chrome do |app|
    Capybara::Selenium::Driver.new(app, browser: :chrome, options: browser_options)
  end

  if ENV["SYSTEM_TESTS_BROWSER"]
    driven_by :chrome, screen_size: [ 1440, 900 ]
  else
    driven_by :chrome_headless, screen_size: [ 1440, 900 ]
  end

  include AxeAssertions

  teardown { emulate_color_scheme(nil) if @color_scheme_emulated }

  # Both themes follow the system's colour scheme (ui-style.md §2), so a test picks one by emulating it. The emulation
  # outlives the page, so teardown clears it for the next test.
  def emulate_color_scheme(scheme)
    @color_scheme_emulated = scheme.present?
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia",
      features: [ { name: "prefers-color-scheme", value: scheme.to_s } ])
  end
end

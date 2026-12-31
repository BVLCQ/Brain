require "test_helper"
require "capybara/selenium/driver"
require_relative "support/axe_assertions"
require_relative "support/failure_trace"
require_relative "support/stale_inspector"
require_relative "support/trusted_types"
require_relative "support/unflushed_disk"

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
  include UnflushedDisk::Case

  DESKTOP = [ 1440, 900 ].freeze
  MOBILE = [ 390, 844 ].freeze
  # An iPad in landscape: keys on, since its Safari sends a Macintosh user agent, and a board that still scrolls sideways.
  TABLET = [ 1024, 768 ].freeze
  # Blink's numbers for a pointer that hovers and is fine.
  MOUSE = "primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4"

  # Icon buttons are named by aria-label (ui-style.md §9), so tests find them by the name a screen reader reads.
  Capybara.enable_aria_label = true

  # How long an element may take to come, the settled waits' own bound. With four browsers on one machine (A-20) an answer
  # passed Capybara's 2 s on 19 tests of 606. What never comes still fails, and what comes is not waited for longer.
  Capybara.default_max_wait_time = AxeAssertions::SETTLE_WAIT

  def self.browser_options(width, height)
    Selenium::WebDriver::Chrome::Options.new.tap do |opts|
      opts.add_argument("--window-size=#{width},#{height}")
      # Chrome keeps a window at least 500 px wide, so a phone's width is emulated rather than set (testing.md §4).
      opts.add_emulation(device_metrics: { width:, height:, pixelRatio: 1, touch: true }) if width < 500
      opts.add_argument("--disable-extensions")
      opts.add_argument("--disable-renderer-backgrounding")
      opts.add_argument("--disable-backgrounding-occluded-windows")
      opts.add_argument("--deny-permission-prompts")
      opts.add_argument("--enable-automation")
      # The browser's console, which the route sweep reads for errors (P2-15).
      opts.add_option("goog:loggingPrefs", { browser: "ALL" })

      # The CI job container (A-12) runs as uid 1000 with every capability dropped, a small /dev/shm and Debian's
      # Chromium instead of Chrome, whose paths the image names. A developer's machine sets none of this.
      if ENV["CI"]
        opts.add_argument("--no-sandbox")
        opts.add_argument("--disable-dev-shm-usage")
        opts.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"].present?
        # A container has no mouse, and its Chrome says so: no `@media (hover: hover)` rule applied there.
        opts.add_argument("--blink-settings=#{MOUSE}") unless width < 500
      end
    end
  end

  if ENV["CI"] && ENV["CHROMEDRIVER_PATH"].present?
    Selenium::WebDriver::Chrome::Service.driver_path = ENV["CHROMEDRIVER_PATH"]
  end

  { chrome: DESKTOP, chrome_mobile: MOBILE, chrome_tablet: TABLET }.each do |name, size|
    Capybara.register_driver :"#{name}_headless" do |app|
      Capybara::Selenium::Driver.new(app, browser: :chrome, options: browser_options(*size).tap { it.add_argument("--headless=new") })
    end

    Capybara.register_driver name do |app|
      Capybara::Selenium::Driver.new(app, browser: :chrome, options: browser_options(*size))
    end
  end

  def self.drive_at(size, driver)
    driven_by ENV["SYSTEM_TESTS_BROWSER"] ? driver : :"#{driver}_headless", screen_size: size
  end

  drive_at DESKTOP, :chrome

  # The pages show the fixtures' days and clock times in any machine zone, the CI's included (B-14).
  include AxeAssertions, MachineZone

  # What the page and the server did, printed when a test fails.
  include FailureTrace

  # What writes HTML from a string, listed as the tests go.
  include TrustedTypes

  teardown { emulate_media("prefers-color-scheme" => nil, "prefers-reduced-motion" => nil) if @emulated_media.present? }

  # Both themes follow the system's colour scheme (ui-style.md §2), so a test picks one by emulating it. The emulation
  # outlives the page, so teardown clears it for the next test.
  def emulate_color_scheme(scheme)
    emulate_media("prefers-color-scheme" => scheme.to_s)
  end

  # Drawers slide in; with reduced motion they are in place at once (ui-style.md §8), so a check reads the settled page.
  def reduce_motion
    emulate_media("prefers-reduced-motion" => "reduce")
  end

  # A press that submits, waited for until its answer's page is drawn: the page a save leads to, or the form that comes back
  # refused. A test that submits waits for this event and never for a time, since the owner loses nothing when the page is
  # late (#104). SETTLE_WAIT is only the ceiling that a lost answer runs into, and the failure's trace then tells it.
  # The answer has to be a page: a stream draws none. Where a test is about what happens before the answer is drawn, it
  # holds the pieces itself instead.
  def until_answered(&press)
    until_drawn("submit", &press)
  end

  # A gate takes no key until it could be read (dialog_controller, keyboard.md §1): a test that approves with one waits as he does.
  def until_read
    assert_selector page.document, "dialog[open][data-dialog-read]"
    assert_no_selector page.document, "dialog[open][data-controller~=dialog]:not([data-dialog-read], [data-dialog-form-value])"
  end

  # Another's write, waited for until the refresh it sends is drawn on this page. One heard before it is drawn first, or its
  # visit would drop this one's (failure_trace.js).
  def until_refreshed(&write)
    assert_no_selector page.document, "html[data-refresh-due]", visible: :all, wait: SETTLE_WAIT
    until_drawn("refresh", &write)
  end

  # A click that leads to a page much like this one, waited for until that page is drawn. What the next click looks for is on both, and a
  # press on the old one, let go on the new, is no click at all.
  def until_visited(path, &press)
    until_drawn("visit", path, &press)
  end

  # The mark on <html> stays through a morph and a replaced body, and a full load takes it away with the page.
  def until_drawn(awaited, path = nil)
    page.execute_script(<<~JS, awaited, path)
      const html = document.documentElement, awaited = html.dataset.awaited = arguments[0], path = arguments[1]
      const after = (name, matches, next) => addEventListener(name, function heard(event) {
        if (!matches(event)) return
        removeEventListener(name, heard)
        next(event)
      })
      const drawn = (event) => after(event, () => true, () => delete html.dataset.awaited)

      if (awaited === "submit") {
        after("turbo:submit-end", ({ detail }) => detail.fetchResponse, ({ detail }) => drawn(detail.success ? "turbo:load" : "turbo:render"))
      } else if (awaited === "visit") {
        after("turbo:load", ({ detail }) => new URL(detail.url).pathname === path, () => delete html.dataset.awaited)
      } else {
        after("turbo:before-stream-render", ({ target }) => target.getAttribute("action") === "refresh",
          () => after("turbo:visit", () => true, () => drawn("turbo:load")))
      }
    JS
    yield
    assert_no_selector page.document, "html[data-awaited]", visible: :all, wait: SETTLE_WAIT
  end
  private :until_drawn

  # Chrome replaces the whole list on each call, so every feature emulated so far is sent again.
  def emulate_media(features)
    names = ((@emulated_media || {}).keys + features.keys).uniq
    @emulated_media = (@emulated_media || {}).merge(features).compact_blank
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia",
      features: names.map { { name: it, value: @emulated_media[it].to_s } })
  end
end

# The mobile subset (testing.md §4, E-21): the shell, the drawer and the main pages at a phone's 390×844.
class MobileSystemTestCase < ApplicationSystemTestCase
  include TextFit
  drive_at MOBILE, :chrome_mobile
end

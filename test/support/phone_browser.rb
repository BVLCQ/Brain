require "support/phone_door"
require "support/phone_front"
require "puma/server"

# A real browser as the owner's phone (P8-18): Chrome, with a phone's size, touch and name, at the way's own `https` address. In front of a
# Puma with the phone's listener stands PhoneFront, which ends TLS as the way's proxy does and can go away as a computer that sleeps.
module PhoneBrowser
  extend ActiveSupport::Concern
  include PhoneDoor

  WIDTHS = { 360 => 780, 390 => 844, 430 => 932 }.freeze
  ANDROID = "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36"

  # One for each process, made when its first browser is: a test worker is a fork, where no thread of its parent goes on.
  def self.front = @front ||= PhoneFront.new(PhoneDoor::HOST)

  Capybara.register_driver(:phone) do |app|
    options = ApplicationSystemTestCase.browser_options(*ApplicationSystemTestCase::MOBILE)
    options.add_argument("--headless=new") unless ENV["SYSTEM_TESTS_BROWSER"]
    options.add_argument("--host-resolver-rules=MAP #{PhoneDoor::HOST} 127.0.0.1:#{PhoneBrowser.front.port}")
    options.add_argument("--ignore-certificate-errors")
    options.add_argument("--user-agent=#{ANDROID}")
    Capybara::Selenium::Driver.new(app, browser: :chrome, options:)
  end

  included do
    driven_by :phone

    setup do
      listener = TCPServer.new("127.0.0.1", 0)
      Brain::PhonePort.number = listener.addr[1]
      @phones_puma = Puma::Server.new(Rails.application, nil, min_threads: 1, max_threads: 5, log_writer: Puma::LogWriter.strings)
      @phones_puma.binder.ios = [ listener ]
      @phones_puma.run
      Phone::Way.path.write({ extension: "batches", address: PhoneDoor::ORIGIN, door: listener.addr[1] }.to_json)
      PhoneBrowser.front.lead_to listener.addr[1]
      # A form carries its token, as it does in production.
      @forgery_before, ActionController::Base.allow_forgery_protection = ActionController::Base.allow_forgery_protection, true
    end

    teardown do
      screen(*ApplicationSystemTestCase::MOBILE)
      # The browser lets go of the pages first: one that is still asking would hold Puma's stop.
      Capybara.reset_sessions!
      page.driver.browser.execute_cdp("Storage.clearDataForOrigin", origin: PhoneDoor::ORIGIN, storageTypes: "all")
      PhoneBrowser.front.lead_to nil
      @phones_puma&.stop(true)
      ActionController::Base.allow_forgery_protection = @forgery_before
    end
  end

  # Not `visit`, which writes the port of the computer's test server in every address.
  def at_the_phone(path) = page.driver.browser.navigate.to("#{PhoneDoor::ORIGIN}#{path}")

  def front = PhoneBrowser.front

  def screen(width, height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: true)
  end

  # A phone he let in, whose cookie this browser has.
  def let_this_phone_in
    device = in_person { Device.start_pairing }
    secret = Device.offer(device.pairing_code, user_agent: ANDROID)
    let_in(device.reload)
    page.driver.browser.execute_cdp("Network.setCookie", name: Phone::Door::COOKIE, value: secret, url: PhoneDoor::ORIGIN, path: "/", secure: true, httpOnly: true, sameSite: "Strict")
    device
  end
end

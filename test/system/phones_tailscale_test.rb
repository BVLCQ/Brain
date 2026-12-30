require "application_system_test_case"
require "support/fake_tailscale"

# Configurações › Celular with the official extension `tailscale` (P8-17), in a browser, against a program of the test's: what the page says in
# each state, and the address on and off by the keys.
module PhonesTailscaleScreens
  PROBLEMS = { "signed-out" => [ :signed_out, { "status" => :NeedsLogin } ], "stopped" => [ :closed, { "status" => :Stopped } ], "approval" => [ :unapproved, { "status" => :NeedsMachineAuth } ],
    "starting" => [ :starting, { "status" => :Starting } ], "unknown" => [ :unread, { "status" => :Dormindo } ], "https" => [ :https, {} ], "taken" => [ :taken, {} ] }.freeze

  def missing
    use_places @tailscale.join("nada")
    see "missing", "[data-phones-problem]", :missing
    use_places program
  end

  def each_problem
    PROBLEMS.each do |picture, (key, changes)|
      world "status" => status(changes["status"]&.to_s || "Running", https: key != :https), "serve" => (key == :taken ? { "TCP" => (8840..8849).to_h { [ it, { "HTTPS" => true } ] } } : nil)
      see picture, "[data-phones-problem]", key
    end
    world "status" => status, "serve" => nil
  end

  # Funnel by hand, on an address of his that leads to Brain's door: it is there after Brain takes its own back.
  def funnel_beside
    served.deep_merge("TCP" => { "443" => { "HTTPS" => true } }, "Web" => { "#{FakeTailscale::NAME}:443" => { "Handlers" => { "/" => { "Proxy" => FakeTailscale::DOOR } } } }, "AllowFunnel" => { "#{FakeTailscale::NAME}:443" => true })
  end

  def offer_and_let_in
    in_person { Device.start_pairing }
    Device.offer(Device.waiting.pairing_code, user_agent: PhoneDoor::IPHONE)
    let_in Device.waiting
  end

  def see(picture, selector, key = nil)
    visit settings_phones_path
    assert_selector selector, text: key && problem(key)
    assert_operator page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, picture
    assert_no_axe_violations
  end
end

class PhonesTailscaleTest < ApplicationSystemTestCase
  include FakeTailscale, PhonesTailscaleScreens

  setup do
    turn_off_test_extension
    reduce_motion
    visit dev_session_path
  end

  test "says each thing that stops the way, with what to do" do
    missing
    each_problem
  end

  test "goes from the name to the address and back by the keys, with Funnel refused in the middle" do
    see "name", "[data-phones-accept]"
    assert_selector "[data-phones-accept]", text: NAME
    assert_selector "[data-phones-notice]", text: I18n.t("tailscale.notices.plan")
    press "t"
    until_answered { press "l" }
    assert_selector "[data-phones-step=phone]"
    assert_equal URL, Phone::Way.open.origin
    see "address-on", "[data-phones-step=phone]"

    offer_and_let_in
    see "on", "[data-phones-switch=on]"

    world "serve" => funnel_beside
    Phone::WatchJob.perform_now
    see "funnel", "[data-phones-problem]", :funnel
    assert_selector "[data-phones-closed-by-brain]", text: problem(:funnel)

    world "serve" => nil
    visit settings_phones_path
    until_answered { press "l" }
    assert_selector "[data-phones-switch=on]"
    behaves "fail", text: CLOSED
    visit settings_phones_path
    until_answered { press "l" }
    see "leaving", "[data-phones-leaving=tailscale]"
    assert_selector "[data-phones-leaving=tailscale]", text: "Ele tenta de novo a cada minuto, e o endereço sai assim que der."
    assert_nil Phone::Way.open
  end

  test "without permission the page says so in place, with the maker's instructions" do
    behaves "fail", when_asked: DOOR, text: REFUSED
    visit settings_phones_path
    check "accepted"
    click_button I18n.t("configurations.phones.turn_on.turn_on")
    assert_selector "[data-phones-problem]", text: problem(:refused)
    assert_no_axe_violations
  end

  private
    def press(key) = page.driver.browser.action.send_keys(key).perform
end

class PhonesTailscaleMobileTest < MobileSystemTestCase
  include FakeTailscale, PhonesTailscaleScreens

  setup do
    turn_off_test_extension
    reduce_motion
    visit dev_session_path
  end

  test "fits a narrow screen in each state" do
    missing
    each_problem
    see "name", "[data-phones-accept]"
    accept_and_turn_on
    see "address-on", "[data-phones-step=phone]"
    offer_and_let_in
    see "on", "[data-phones-switch=on]"
    world "serve" => funnel_beside
    Phone::WatchJob.perform_now
    see "funnel", "[data-phones-problem]", :funnel
  end
end

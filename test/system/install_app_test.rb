require "application_system_test_case"

# "Instalar como app" in a real browser (P8-04g). Nothing may be installed on this machine, so the test speaks for the
# browser: the real offer, which headless Chrome makes too, never reaches the page, and the test makes its own, with the
# answer of its window; and it says which kind of window Brain is in, which Chrome does not emulate.
module BrowserThatInstalls
  extend ActiveSupport::Concern

  STEP = "/configuracao/app"
  PANEL = "/configuracoes/aparencia?aba=app"

  # Runs before the page's own scripts, on every page loaded whole.
  SPEAK_FOR_THE_BROWSER = <<~JS
    addEventListener("beforeinstallprompt", (event) => { if (event.isTrusted) event.stopImmediatePropagation() }, true)
    const modes = {}, real = window.matchMedia.bind(window)
    const mode = () => sessionStorage.getItem("mode") || "browser"
    window.matchMedia = (query) => {
      const asked = query.match(/display-mode: ([a-z]+)/)?.[1]
      if (!asked) return real(query)
      return modes[asked] ||= Object.defineProperty(new EventTarget(), "matches", { get: () => mode() === asked })
    }
    window.openIn = (next) => {
      sessionStorage.setItem("mode", next)
      Object.values(modes).forEach((list) => list.dispatchEvent(new Event("change")))
    }
  JS

  included do
    setup do
      @spoken = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: SPEAK_FOR_THE_BROWSER)["identifier"]
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
      page.execute_script("openIn('browser')")
      assert_page_settled
    end

    teardown do
      page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @spoken)
    end
  end

  private
    # The browser's offer, as it comes: `answer` is what he says in its window (accepted, dismissed), or nil for one that does
    # not open; `again` makes the browser offer once more after a no, as Chrome does.
    def offer_install(answer: "accepted", again: false)
      page.execute_script(<<~JS, answer, again)
        const [ answer, again ] = arguments
        const offer = () => {
          const event = new Event("beforeinstallprompt", { cancelable: true })
          event.userChoice = new Promise((resolve) => {
            event.prompt = () => {
              window.prompted = (window.prompted || 0) + 1
              if (!answer) return Promise.reject(new DOMException("used", "InvalidStateError"))

              setTimeout(() => {
                resolve({ outcome: answer })
                if (again) setTimeout(offer, 50)
              }, 50)
              return Promise.resolve()
            }
          })
          dispatchEvent(event)
        }
        offer()
      JS
    end

    # A visit of Turbo's own, as a link's: the document stays.
    def follow(path)
      page.execute_script("window.sameDocument = true; Turbo.visit(arguments[0])", path)
      assert_current_path path
      assert_page_settled
      assert page.evaluate_script("window.sameDocument"), "the page was loaded whole"
    end

    def assert_only_message(state)
      assert_selector "[data-install-app-target=message]", count: state ? 1 : 0
      assert_selector "[data-install-app-target=message][data-state=#{state}]" if state
    end
end

class InstallAppSystemTest < ApplicationSystemTestCase
  include BrowserThatInstalls

  INSTALL = "Instalar o Brain como app"

  test "keeps an offer made before the panel was there, and installs by its key, here and on Aparência" do
    offer_install
    follow STEP
    assert_button INSTALL
    follow PANEL
    assert_button INSTALL, count: 1

    find("main h1").click
    page.driver.browser.action.send_keys("i").perform
    assert_only_message "installing"
    assert_no_button INSTALL
    assert_selector "[data-install-app-target=way]"
    assert_equal 1, page.evaluate_script("window.prompted")
    page.execute_script("dispatchEvent(new Event('appinstalled'))")
    assert_only_message "installed"
    assert_no_selector "[data-install-app-target=way]"

    follow STEP
    assert_only_message "installed"
    offer_install
    assert_only_message nil
    assert_button INSTALL
  end

  test "says nothing was installed when he closes the browser's window, and offers again only when the browser does" do
    follow STEP
    offer_install answer: "dismissed"
    click_button INSTALL
    assert_only_message "dismissed"
    assert_no_button INSTALL
    assert_selector "[data-install-app-target=way]"
    assert_equal "status", page.evaluate_script("document.activeElement.getAttribute('role')")

    offer_install answer: "dismissed", again: true
    click_button INSTALL
    assert_button INSTALL
    assert_only_message "dismissed"

    # He decides again, and the browser's window stays open: what he answered before is not said over it.
    page.execute_script("const event = new Event('beforeinstallprompt'); event.prompt = () => new Promise(() => {}); dispatchEvent(event)")
    click_button INSTALL
    assert_no_button INSTALL
    assert_only_message nil
  end

  test "says so when the browser does not open its window" do
    follow STEP
    offer_install answer: nil
    click_button INSTALL
    assert_only_message "unopened"
    assert_no_button INSTALL
    assert_selector "[data-install-app-target=way]"
  end

  # The page Turbo kept has the button; the offer is used by the time he comes back to it.
  test "shows what is true now on a page Turbo kept, and through a live refresh" do
    offer_install answer: "dismissed"
    follow STEP
    assert_button INSTALL
    follow root_path
    page.execute_script("dispatchEvent(new Event('appinstalled'))")
    page.go_back
    assert_current_path STEP
    assert_only_message "installed"
    assert_no_button INSTALL

    until_refreshed { acting_as(:owner) { Shift.add(days: "7", start_time: "08:00", end_time: "12:00") } }
    assert_only_message "installed"
    assert_no_selector "[data-install-app-target=way]"
  end

  test "asks the browser whether Brain is installed already, and believes its offer over that" do
    page.execute_script("navigator.getInstalledRelatedApps = () => Promise.resolve([ { platform: 'webapp' } ])")
    follow STEP
    assert_only_message "installed"

    offer_install
    follow PANEL
    assert_button INSTALL
    assert_only_message nil
  end

  test "knows the app's own window, in full screen too, and the tab it may go back to" do
    offer_install
    follow STEP
    assert_button INSTALL
    in_window "standalone"
    assert_only_message "inside"
    assert_no_button INSTALL
    assert_no_selector "[data-install-app-target=way]"

    in_window "fullscreen"
    assert_only_message "inside"
    visit PANEL
    in_window "browser"
    assert_only_message nil
    assert_selector "[data-install-app-target=way]"
    in_window "fullscreen"
    assert_only_message nil
  end

  test "opens in the app's own window with him inside, on a page loaded whole" do
    in_window "standalone"
    visit STEP
    assert_only_message "inside"
  end

  test "has no key for a button that is not there, and opens the other browsers by theirs" do
    [ STEP, PANEL ].each do |path|
      visit path
      assert_no_selector "[aria-keyshortcuts=i]"
      find("main h1").click
      page.driver.browser.action.send_keys("o").perform
      assert_selector "[data-other-browser=firefox]", text: "O Firefox não instala"
      offer_install
      assert_selector "[aria-keyshortcuts=i]", count: 1
      shortcuts = all("[aria-keyshortcuts]").map { it["aria-keyshortcuts"] }
      assert_equal shortcuts.uniq, shortcuts, path
    end
    visit STEP
    find("main h1").click
    page.driver.browser.action.send_keys("u").perform
    assert_current_path Setup.new.then { it.after(it.find("app"))&.path || root_path }
  end

  %w[ light dark ].each do |scheme|
    test "passes axe with everything open in the #{scheme} theme" do
      emulate_color_scheme scheme
      [ STEP, PANEL ].each do |path|
        visit path
        offer_install answer: "dismissed", again: true
        click_button INSTALL
        assert_only_message "dismissed"
        assert_button INSTALL
        find("summary", text: "Usa outro navegador?").click
        assert_no_axe_violations
      end
    end
  end

  private
    def in_window(mode)
      page.execute_script("openIn(arguments[0])", mode)
    end
end

class InstallAppMobileTest < MobileSystemTestCase
  include BrowserThatInstalls

  test "fits a phone in both places, with the button and the other browsers open" do
    [ STEP, PANEL ].each do |path|
      visit path
      offer_install answer: "dismissed", again: true
      click_button "Instalar o Brain como app"
      assert_only_message "dismissed"
      find("summary", text: "Usa outro navegador?").click
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), path
      assert_empty page.evaluate_script(<<~JS), "#{path}: a part of the panel is cut"
        [ ...document.querySelectorAll("#install-app, #install-app *") ].filter((e) => e.checkVisibility() && e.scrollWidth > e.clientWidth + 1 && getComputedStyle(e).display !== "inline").map((e) => e.className)
      JS
      assert_no_axe_violations
    end
  end
end

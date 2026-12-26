require "application_system_test_case"
require_relative "../support/login_service"

# A máquina in a real browser (P8-04f): its keys, a time added over the day's line, the switch, and both themes.
class SetupMachineSystemTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    @service = LoginService.new(@health_machine.data_dir.join("home"))
    @health_machine.login_start = @service.login_start
    visit dev_session_path
    assert_selector "h1", text: "Início"
    visit "/configuracao/maquina"
    assert_selector "h1", text: "A máquina"
  end

  test "turns the Auto-sync on, adds a time, keeps Brain from starting with the system and checks the computer, by the keyboard" do
    press "l"
    assert_selector "[data-auto-sync][data-enabled=true]"
    until_answered { click_button "Antes do primeiro turno", exact: false }
    assert_selector "[data-mark]:not(.opacity-40)", count: 1, visible: :all
    press "i"
    assert_selector "[data-login-start=off] [role=switch][aria-checked=false]"
    assert_not @service.opens_at_login
    press "m"
    assert_selector "[data-step=clock]"
    assert_selector "h1", text: "A máquina"
  end

  %w[ light dark ].each do |scheme|
    test "has no accessibility violation in the #{scheme} theme, with the table open" do
      acting_as(:owner) { Setup::MachineCheck.start }
      emulate_color_scheme(scheme)
      visit "/configuracao/maquina"
      find("#setup-systems summary").click
      assert_selector "#setup-systems td", text: "OrbStack"
      assert_no_axe_violations
    end
  end

  private
    def press(key)
      find("main h1").click
      until_answered { page.driver.browser.action.send_keys(key).perform }
    end
end

class SetupMachineMobileTest < MobileSystemTestCase
  # The pairs of the review, and a day full of them.
  [ %w[ 18:00 22:00 ], %w[ 19:00 22:00 ], %w[ 21:30 ], %w[ 19:30 22:00 ], %w[ 00:00 07:40 12:00 19:00 22:00 23:59 ] ].each do |times|
    test "writes #{times.to_sentence} inside the line and apart, on a phone" do
      acting_as(:owner) { times.each { Preference.current.add_auto_sync_time(it) } }
      visit dev_session_path
      assert_selector "h1", text: "Início"
      visit "/configuracao/maquina"
      assert_selector "[data-mark]", count: times.size, visible: :all
      outside, crossed, widest = page.evaluate_script(<<~JS)
        (() => {
          const line = document.querySelector("[data-day] [role=img]"), room = line.getBoundingClientRect()
          const names = [ ...line.querySelectorAll(".font-mono") ].map((name) => name.getBoundingClientRect()).sort((a, b) => a.left - b.left)
          return [ names.filter((name) => name.left < room.left - 1 || name.right > room.right + 1).length,
            names.filter((name, at) => at && name.left < names[at - 1].right).length, Math.max(...names.map((name) => name.width)) / room.width * 1440 ]
        })()
      JS
      assert_equal [ 0, 0 ], [ outside, crossed ]
      assert_operator widest, :<=, Setup::Day::LABEL_ROOM, "a written time takes more of the line than the day counts"
    end
  end
end

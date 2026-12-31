require "application_system_test_case"

# The size of the targets of Configurações' navigation (ui-style.md §8: "Targets are at least 24×24 px"), read from the box
# itself. The links are 32 px tall by daisyUI's fixed tab height, whatever the font draws. Issue #189 measured them at
# 18 px in a worktree that had not built its stylesheet: a page rendered without it draws the tabs at their text's height,
# and that is what this test names. So every rendered link's box is read as two lower bounds, never an exact pixel: true
# on every machine, red wherever a box is short or the stylesheet is missing. The menu
# of sections is the sidebar's (P2-17): beside the page on a computer, and in the drawer on a phone, where it is measured open.
module SettingsTargets
  TAB_BOXES = <<~JS
    Array.from(document.querySelectorAll("main .tabs .tab, #settings-menu a, #settings-menu button"))
      .filter((link) => link.getClientRects().length > 0)
      .map((link) => [ link.textContent.trim(), +link.getBoundingClientRect().width.toFixed(1), +link.getBoundingClientRect().height.toFixed(1) ])
  JS

  private
    def assert_settings_targets_at_least_24
      assert_page_settled
      boxes = page.evaluate_script(TAB_BOXES)
      refute_empty boxes, "no link of Configurações' navigation is rendered on #{page.current_path}"
      short = boxes.reject { |_, width, height| width >= 24 && height >= 24 }
      assert_empty short, "on #{page.current_path} a link's box is under 24 px (width, height): #{short.map { it[1..] }.inspect}"
    end
end

class SettingsTabsDesktopSystemTest < ApplicationSystemTestCase
  include SettingsTargets

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  # Rotina has no bar of tabs of its own.
  test "keeps every link of Configurações' navigation at least 24 by 24 px at the desktop width" do
    [ settings_routine_path, settings_profile_path, settings_appearance_path ].each do |path|
      visit path
      assert_selector "main h1"
      assert_settings_targets_at_least_24
    end
  end
end

class SettingsTabsMobileSystemTest < MobileSystemTestCase
  include SettingsTargets

  setup do
    reduce_motion
    visit dev_session_path
  end

  test "keeps every link of Configurações' navigation at least 24 by 24 px at a phone's width" do
    [ settings_routine_path, settings_profile_path, settings_appearance_path ].each do |path|
      visit path
      assert_selector "main h1"
      click_button "Abrir o menu"
      assert_selector "#settings-menu", visible: true
      assert_settings_targets_at_least_24
    end
  end

  # On a phone he has to be able to see which section he is in (#396): the page's title says it closed, and the drawer marks it, clear of
  # its edges, with every other section whole inside it, by wide letters too.
  test "opens the drawer with the section he is in marked and in sight, and no section cut" do
    sections = Nav.settings.values_at(0, -1) + Nav.settings.select { it.path.in?([ settings_appearance_path, settings_sources_path, settings_memory_path ]) }
    assert_equal 5, sections.size
    visit sections.first.path

    at_phone_widths do
      assert_opens_on sections
      with_wide_letters { assert_opens_on sections.reverse }
    end
  end

  private
    # Each section, by its own link: Turbo keeps the letters and the width from one page to the next.
    def assert_opens_on(sections)
      sections.each do |section|
        name = I18n.t(section.label)
        click_button "Abrir o menu"
        within("#settings-menu") { click_link name, exact: true }
        assert_current_path section.path
        assert_no_selector "#settings-menu", visible: true
        assert_page_settled
        assert_equal 0, page.evaluate_script("window.scrollY")

        click_button "Abrir o menu"
        assert_selector "#settings-menu a[aria-current=page]", text: name, exact_text: true
        marked, cut = page.evaluate_script(<<~JS)
          (() => {
            const drawer = document.querySelector(".drawer-side").getBoundingClientRect(), aside = document.querySelector("#shell-sidebar").getBoundingClientRect()
            const { top, bottom } = document.querySelector("#settings-menu [aria-current=page]").getBoundingClientRect()
            const links = [ ...document.querySelectorAll("#settings-menu a, #settings-menu h2") ]
            return [ top >= drawer.top && bottom <= drawer.bottom, links.filter((it) => it.getBoundingClientRect().right > aside.right || it.scrollWidth > it.clientWidth).map((it) => it.textContent.trim()) ]
          })()
        JS
        assert marked, "#{name} is in sight"
        assert_empty cut
        click_button "Fechar o menu"
      end
    end
end

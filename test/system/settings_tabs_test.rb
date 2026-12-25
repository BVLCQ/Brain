require "application_system_test_case"

# The size of the targets of Configurações' navigation (ui-style.md §8: "Targets are at least 24×24 px"), read from the box
# itself. axe's target-size is the right rule, but it only tells the truth where the real font renders: #189 was measured
# on a Mac, at 18 px, on pages CI's fonts drew 24 px or more, so CI was green and the Mac red. So every rendered link's
# box is read as two lower bounds, never an exact pixel: true on every machine, red wherever a box is short. The bar of
# layouts/settings is a phone's; on a computer the same section menu is a column.
module SettingsTargets
  TAB_BOXES = <<~JS
    Array.from(document.querySelectorAll("main .tabs .tab, main nav[aria-label] .menu a"))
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

  # At the desktop width the section's column of links renders in place of its bar; Rotina has no bar of its own.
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

  test "keeps every tab link of Configurações at least 24 by 24 px at a phone's width" do
    [ settings_routine_path, settings_profile_path, settings_appearance_path ].each do |path|
      visit path
      assert_selector "main h1"
      assert_settings_targets_at_least_24
    end
  end
end

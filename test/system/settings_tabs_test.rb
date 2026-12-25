require "application_system_test_case"

# The size of the targets of Configurações' navigation (ui-style.md §8: "Targets are at least 24×24 px"), read from the box
# itself. The links are 32 px tall by daisyUI's fixed tab height, whatever the font draws. Issue #189 measured them at
# 18 px in a worktree that had not built its stylesheet: a page rendered without it draws the tabs at their text's height,
# and that is what this test names. So every rendered link's box is read as two lower bounds, never an exact pixel: true
# on every machine, red wherever a box is short or the stylesheet is missing. The bar of layouts/settings is a phone's;
# on a computer the same section menu is a column.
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

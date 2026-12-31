require "application_system_test_case"
require_relative "../support/importing"

# Importar do Brain 2 into a Brain that has records (P9-01c), in a real browser: the gate, the switch followed from the import's page and
# the way back it offers, by the keyboard and on a phone. The switch runs in the scratch installation of Restoring.
module ImportReplaceSteps
  extend ActiveSupport::Concern
  include Importing

  included do
    setup do
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
      visit "/configuracoes/instancia/importar"
    end
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end

    def assert_gate = assert_selector("dialog[open] [data-gate-preview]", text: "Para voltar: antes da troca", wait: AxeAssertions::SETTLE_WAIT)

    def switch_over
      write_rows data.join("storage", primary), Restoring::OPENINGS
      yield
      assert_selector "h1", text: "Relatório de conferência"
      assert_selector "[data-restore-job] li[data-step]", count: 8
    end

    def land
      perform_enqueued_jobs
      first_start
      visit "/configuracoes/instancia/importar/relatorio"
      assert_selector "[data-import-replaced=done]", text: "está guardado inteiro"
    end
end

class ImportReplaceSystemTest < ApplicationSystemTestCase
  include ImportReplaceSteps

  test "replaces this Brain and asks for the way back, by the keyboard" do
    assert_selector "[data-import-replaces]"
    assert_no_axe_violations
    fill_in "import-folder", with: @brain2.to_s
    press :control, :enter
    assert_gate
    assert_no_axe_violations
    until_read
    switch_over { press "a" }
    assert_no_axe_violations
    land
    find("main h1").click
    press "v"
    assert_selector "dialog[open] [data-gate-preview]", text: "O Brain anterior, como estava em", wait: AxeAssertions::SETTLE_WAIT
    press :escape
    assert_no_selector "dialog[open]"
    find("main h1").click
    press "b"
    assert_selector "h1", text: "Backup"
  end

  test "looks at the keys of Brain 2 by the keyboard, on the same page" do
    MemorySetup.delete_all
    add_keys(@brain2)
    fill_in "import-keys-folder", with: @brain2.to_s
    find("main h1").click
    press "k"
    assert_selector "dialog[open] [data-gate-preview]", text: "passa a ser o provedor escolhido", wait: AxeAssertions::SETTLE_WAIT
  end
end

class ImportReplaceOnAPhoneTest < MobileSystemTestCase
  include ImportReplaceSteps

  test "fits a phone at every step, in both themes" do
    assert_fits
    fill_in "import-folder", with: @brain2.to_s
    click_button "Conferir e trocar"
    assert_gate
    assert_fits
    emulate_color_scheme "dark"
    switch_over { click_button "Trocar pelo importado" }
    assert_fits
    land
    assert_fits
    emulate_color_scheme "light"
    assert_fits
  end

  private
    def assert_fits
      assert_page_settled
      wide, window = with_wide_letters { page.evaluate_script("[ document.documentElement.scrollWidth, document.documentElement.clientWidth ]") }
      assert_operator wide, :<=, window, current_path
      assert_no_axe_violations
    end
end

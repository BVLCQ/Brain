require "application_system_test_case"

# The page the launcher opens under WSL2 (spec/08 §3): a file of the owner's that sends the browser on to the one-time link. What comes
# from a file is cross-site to Brain, so the SameSite=Strict cookie the link sets is not sent with the redirect that follows it.
class LaunchPageTest < ApplicationSystemTestCase
  setup do
    @data_dir = Dir.mktmpdir
    @previous_data_dir = ENV["BRAIN_DATA_DIR"]
    ENV["BRAIN_DATA_DIR"] = @data_dir
  end

  teardown do
    @previous_data_dir ? ENV["BRAIN_DATA_DIR"] = @previous_data_dir : ENV.delete("BRAIN_DATA_DIR")
    FileUtils.remove_entry(@data_dir)
  end

  test "signs the owner in from the page in his data folder, and spends the code once" do
    visit "/up"
    address = URI(page.current_url).then { "http://#{it.host}:#{it.port}" }
    code = LaunchCode.mint
    launch = File.join(@data_dir, "abrir.html")
    File.write(launch, %(<!DOCTYPE html><meta charset="utf-8"><meta name="referrer" content="no-referrer"><meta http-equiv="refresh" content="0;url=#{address}/session/new?code=#{code}">))

    page.driver.browser.navigate.to "file://#{launch}"

    assert_selector "h1", text: "Início"
    assert_current_path "/"
    page.driver.browser.navigate.to "file://#{launch}"
    assert_selector "h1", text: "Entre pelo ícone do Brain"
  end
end

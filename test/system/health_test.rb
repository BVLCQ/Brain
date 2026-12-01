require "application_system_test_case"

class HealthTest < ApplicationSystemTestCase
  test "serves /up health check at the configured desktop viewport" do
    visit rails_health_check_path

    assert_selector "body"
    width = page.evaluate_script("window.innerWidth")
    assert_equal 1440, width
  end
end

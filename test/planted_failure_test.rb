require "test_helper"

# Negative control for the CI proof (P0-09): fails only where CI=true, which the ci-ruby image sets.
class PlantedFailureTest < ActiveSupport::TestCase
  test "planted failure (must turn CI red)" do
    assert_equal "local", ENV.fetch("CI", "local")
  end
end

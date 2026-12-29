require "test_helper"
require "yaml"

# Which package an update asks for (P8-01, P8-11): the platform's name in the release, from the Ruby that runs Brain.
class Update::PlatformTest < ActiveSupport::TestCase
  test "names the package of each machine, by its processor" do
    { %w[apple_silicon arm64] => "macos-arm64", %w[intel_mac x86_64] => "macos-x86_64", %w[linux x86_64] => "linux-x86_64",
      %w[linux aarch64] => "linux-arm64", %w[wsl2 x86_64] => "linux-x86_64" }.each do |(kind, cpu), platform|
      assert_equal platform, Update.platform(kind, cpu:), kind
    end
  end

  test "names only packages the release workflow builds, and leaves none unasked" do
    built = YAML.safe_load_file(Rails.root.join(".github/workflows/release.yml")).dig("jobs", "build", "strategy", "matrix", "include").map { it["platform"] }
    asked = Brain::Platform::KINDS.product(%w[arm64 x86_64]).map { |kind, cpu| Update.platform(kind, cpu:) }

    assert_equal built.sort, asked.uniq.sort
  end
end

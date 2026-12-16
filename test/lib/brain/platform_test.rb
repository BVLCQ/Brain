require "test_helper"

# The machine Brain runs on (N-10, P5-08): a Mac with Apple Silicon, an Intel Mac, Linux, or Windows through WSL2, read
# from Ruby's build and the kernel's release, and set by hand in tests.
class Brain::PlatformTest < ActiveSupport::TestCase
  test "tells the four machines apart" do
    {
      [ "darwin25", "arm64", "" ] => "apple_silicon",
      [ "darwin25", "aarch64", "" ] => "apple_silicon",
      [ "darwin25", "x86_64", "" ] => "intel_mac",
      [ "linux-gnu", "x86_64", "6.8.0-49-generic" ] => "linux",
      [ "linux-gnu", "aarch64", "6.8.0-49-generic" ] => "linux",
      [ "linux-gnu", "x86_64", "5.15.167-microsoft-standard-WSL2" ] => "wsl2"
    }.each do |(host_os, cpu, kernel), kind|
      assert_equal kind, Brain::Platform.detect(host_os:, cpu:, kernel:).kind, [ host_os, cpu, kernel ].inspect
    end
  end

  test "answers whether MLX runs here, on a Mac with Apple Silicon only" do
    assert Brain::Platform.new("apple_silicon").apple_silicon?
    %w[ intel_mac linux wsl2 ].each { assert_not Brain::Platform.new(it).apple_silicon?, it }
  end

  test "refuses a machine it does not know" do
    assert_raises(ArgumentError) { Brain::Platform.new("windows") }
  end

  test "runs a block as another machine, and comes back" do
    here = Brain::Platform.current.kind

    Brain::Platform.as("wsl2") { assert_equal "wsl2", Brain::Platform.current.kind }
    assert_raises(RuntimeError) { Brain::Platform.as("linux") { raise "falhou" } }

    assert_equal here, Brain::Platform.current.kind
  end
end

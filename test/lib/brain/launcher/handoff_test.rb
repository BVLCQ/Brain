require "test_helper"

# The one-time code that opens the owner's session (spec/01 §8), voided when no browser redeemed it, and never a later
# launch's own (spec/08 §3).
class Brain::Launcher::HandoffTest < ActiveSupport::TestCase
  setup do
    @home = Pathname(Dir.mktmpdir("brain-handoff-"))
    @data = @home.join(".local/share/brain").tap(&:mkpath)
    instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => @data.to_s }, home: @home, host_os: "linux-gnu", kernel_release: "6.8.0")
    @handoff = Brain::Launcher::Handoff.new(instance)
  end

  teardown { FileUtils.rm_rf(@home) }

  test "voids its own code and page, and leaves nothing behind" do
    code = @handoff.mint
    page = @handoff.page(code)

    @handoff.void(code, page:)

    assert_empty @data.children
  end

  test "leaves the code a later launch minted in place, the owner's alone" do
    code = @handoff.mint
    newer = @handoff.mint

    @handoff.void(code)

    assert_equal newer, @data.join("launch-code").read
    assert_equal 0o600, @data.join("launch-code").stat.mode & 0o777
    assert_equal [ "launch-code" ], @data.children.map { it.basename.to_s }
  end

  test "voids nothing when the browser already redeemed the code" do
    code = @handoff.mint
    File.delete(@data.join("launch-code"))

    assert_nothing_raised { @handoff.void(code) }
    assert_empty @data.children
  end
end

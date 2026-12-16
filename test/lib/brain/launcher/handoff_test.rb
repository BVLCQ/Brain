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

  # Stands in for the filesystem calls void makes, so a test can slip a newer launch in at an exact step.
  module Spy
    class << self
      attr_accessor :on_rename, :on_remove
    end

    module FileHooks
      def rename(from, to)
        Spy.on_rename&.call(to)
        super
      end
    end

    module FileUtilsHooks
      def rm_f(*paths, **)
        Spy.on_remove&.call(paths.flatten)
        super
      end
    end

    File.singleton_class.prepend(FileHooks)
    FileUtils.singleton_class.prepend(FileUtilsHooks)
  end

  teardown { Spy.on_rename = Spy.on_remove = nil }

  test "puts a newer launch's code back before its page goes" do
    code = @handoff.mint
    page = @handoff.page(code)
    path = @data.join("launch-code")
    seen = []

    # A newer launch mints its code between void's read and its rename: the renamed file then holds the newer one.
    Spy.on_rename = ->(to) { path.write("a-newer-launch") if to.to_s.end_with?(".void") }
    Spy.on_remove = ->(paths) { seen << (path.file? ? path.read : nil) if paths.include?(page) }

    @handoff.void(code, page:)

    assert_equal [ "a-newer-launch" ], seen, "the page went while the newer code was missing"
    assert_not page.exist?
    assert_equal "a-newer-launch", path.read
    assert_equal 0o600, path.stat.mode & 0o777
    assert_equal [ "launch-code" ], @data.children.map { it.basename.to_s }
  end

  test "never moves a code that is not this one aside" do
    @handoff.mint
    newer = @handoff.mint
    renames = []
    Spy.on_rename = ->(to) { renames << to }

    @handoff.void("an-old-code")

    assert_empty renames, "a code that is not this one was moved aside"
    assert_equal newer, @data.join("launch-code").read
  end
end

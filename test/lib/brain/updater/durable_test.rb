require "test_helper"

# The flushes the updater goes live by (spec/08 §5 rule 2): on macOS F_FULLFSYNC, which asks the drive itself to write
# out, with the plain fsync when a file system does not take it; elsewhere fsync. The journal's own writes go through it.
class Brain::Updater::DurableTest < ActiveSupport::TestCase
  # Stands in for an open file: records what it was asked, and refuses F_FULLFSYNC when told to.
  class SpyIO
    attr_reader :calls

    def initialize(refuse: false) = (@calls, @refuse = [], refuse)

    def fcntl(command, *)
      @calls << [ :fcntl, command ]
      raise Errno::ENOTSUP if @refuse

      0
    end

    def fsync = (@calls << [ :fsync ]) && 0
  end

  test "asks the drive itself to write out on macOS: F_FULLFSYNC, and no plain fsync after it" do
    io = SpyIO.new

    Brain::Updater::Durable.new(darwin: true).sync(io)

    assert_equal [ [ :fcntl, 51 ] ], io.calls
  end

  test "falls back to fsync on macOS when the file system does not take F_FULLFSYNC" do
    io = SpyIO.new(refuse: true)

    Brain::Updater::Durable.new(darwin: true).sync(io)

    assert_equal [ [ :fcntl, 51 ], [ :fsync ] ], io.calls
  end

  test "uses fsync elsewhere, and never F_FULLFSYNC" do
    io = SpyIO.new

    Brain::Updater::Durable.new(darwin: false).sync(io)

    assert_equal [ [ :fsync ] ], io.calls
  end

  test "flushes real files and folders on this machine, whichever it is" do
    Dir.mktmpdir("brain-durable-") do |dir|
      File.write(File.join(dir, "a"), "x")
      durable = Brain::Updater::Durable.new

      assert durable.file(File.join(dir, "a"))
      assert durable.dir(dir)
    end
  end

  test "the journal's writes are flushed through it, file and folder" do
    Dir.mktmpdir("brain-durable-") do |dir|
      synced = []
      durable = Brain::Updater::Durable.new(darwin: true)
      durable.define_singleton_method(:sync) { |io| synced << io.path; super(io) }
      job = Brain::Updater::Job.new(dir, durable:)

      job.start({ "version" => "3.0.1" })
      job.journal!("staged")

      assert_equal 4, synced.size
      assert synced.each_slice(2).all? { |file, folder| file.end_with?(".partial") && folder == dir }, synced.inspect
    end
  end
end

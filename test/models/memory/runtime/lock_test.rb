require "test_helper"

# The container and volume lock (P5-01, spec/05 §1): one atomic flock per Compose project, taken without waiting. The
# contention is a real second process holding the lock, as another worker would (pitfall 31), and the lock comes free
# when that process dies, however it dies.
class Memory::Runtime::LockTest < ActiveSupport::TestCase
  setup do
    @dir = Pathname(Dir.mktmpdir("brain-lock-"))
    @lock = Memory::Runtime::Lock.new(@dir, "brain3-memory")
  end

  teardown { FileUtils.rm_rf(@dir) }

  test "holds the project's lock while the block runs, and lets it go after, raise or not" do
    ran = false
    @lock.hold do
      ran = true
      assert @lock.held?
    end

    assert ran
    assert_not @lock.held?
    assert_raises(RuntimeError) { @lock.hold { raise "falhou no meio" } }
    assert_not @lock.held?
  end

  test "refuses at once, without waiting, while another process holds it, and takes it once that one dies" do
    holder = hold_from_another_process

    assert @lock.held?
    assert_raises(Memory::Runtime::Lock::Busy) { @lock.hold { flunk "two workers held the lock" } }

    Process.kill("KILL", holder)
    Process.wait(holder)
    taken = false
    @lock.hold { taken = true }
    assert taken, "the system dropped the dead holder's lock"
  end

  test "refuses a second holder in the same process too: two workers never both hold it" do
    @lock.hold do
      assert_raises(Memory::Runtime::Lock::Busy) { Memory::Runtime::Lock.new(@dir, "brain3-memory").hold { flunk "held twice" } }
    end
  end

  test "keeps one lock per project, so another project's work goes on" do
    @lock.hold do
      other = false
      Memory::Runtime::Lock.new(@dir, "brain-dev").hold { other = true }
      assert other
    end
  end

  test "keeps the file, the owner's alone, where the data folder keeps what Brain writes as it runs" do
    @lock.hold { }

    file = @dir.join("tmp/memory/brain3-memory.lock")
    assert file.exist?
    assert_equal 0o600, file.stat.mode & 0o777
  end

  test "refuses a project name that could step out of its folder" do
    [ "../brain3-memory", "brain3/memory", "", "Brain3", "brain3-memory " ].each do |name|
      assert_raises(ArgumentError, name.inspect) { Memory::Runtime::Lock.new(@dir, name) }
    end
  end

  private
    # A Ruby that takes the same file's lock as the runtime does and says so, then sleeps until it is killed.
    def hold_from_another_process
      file = @dir.join("tmp/memory/brain3-memory.lock")
      file.dirname.mkpath
      reading, writing = IO.pipe
      script = "f = File.open(ARGV[0], File::RDWR | File::CREAT, 0o600); f.flock(File::LOCK_EX); puts 'locked'; STDOUT.flush; sleep"
      pid = Process.spawn(RbConfig.ruby, "-e", script, file.to_s, out: writing, err: File::NULL)
      writing.close
      assert_equal "locked\n", reading.gets
      pid
    ensure
      reading&.close
    end
end

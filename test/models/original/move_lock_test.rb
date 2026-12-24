require "test_helper"

# The lock of a moved file's place (P3-12c): one holder at a time, nobody waits, a dead holder's is free, and the file it
# is made of goes with it.
class Original::MoveLockTest < ActiveSupport::TestCase
  include DiskFixtures

  MARK = "0123456789abcdef"

  teardown { FileUtils.rm_rf(folder) }

  test "has one holder at a time, says whether it is the move, and answers at once" do
    held = Original::MoveLock.take(MARK, leaving: true)
    assert_equal MARK, held.mark

    began = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_nil Original::MoveLock.take(MARK)
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - began, :<, 1
    assert Original::MoveLock.leaving?(MARK)
    assert Original::MoveLock.take("fedcba9876543210").tap(&:release), "another file's is free"

    2.times { held.release }
    assert_empty folder.glob("*")
    assert_not Original::MoveLock.leaving?(MARK)

    again = Original::MoveLock.take(MARK)
    assert_not Original::MoveLock.leaving?(MARK), "an undo's says nothing of leaving"
    assert Original::MoveLock.coming_back?(MARK), "and says it is coming back"
    again.release
  end

  test "is free once its holder is killed, whatever it had written" do
    ready, tell = IO.pipe
    holder = fork do
      Original::MoveLock.take(MARK, leaving: true)
      tell.write("x") && sleep
    end
    ready.read(1)
    assert_nil Original::MoveLock.take(MARK)

    Process.kill(:KILL, holder)
    Process.wait(holder)

    lock = Original::MoveLock.take(MARK)
    assert_not_nil lock
    assert_not Original::MoveLock.leaving?(MARK), "what the dead one said is gone"
  ensure
    lock&.release
  end

  # Whoever is refused reads the word to say why. Only an undo's own word may be answered as an undo under way: for an
  # instant at the end of a move the holder has let its file go and not yet its lock, and that was answered as an undo.
  test "is coming back only by an undo's own word: never for a move's, for none written yet, or for no file" do
    move = Original::MoveLock.take(MARK, leaving: true)
    unsaid = Original::MoveLock.take("fedcba9876543210").tap { it.instance_variable_get(:@file).truncate(0) }

    refute Original::MoveLock.coming_back?(MARK), "a move holds it"
    refute Original::MoveLock.coming_back?("fedcba9876543210"), "the word is not written yet"
    refute Original::MoveLock.coming_back?("ffffffffffffffff"), "the holder's file went between the two lines"
  ensure
    move&.release
    unsaid&.release
  end

  # Its last holder takes the file away while another has it open and is about to lock it: that one's would be a lock
  # nobody else could find.
  test "never holds a file whose name is gone" do
    first = Original::MoveLock.take(MARK)
    just_after(File, :open) { |*| first.release }

    second = Original::MoveLock.take(MARK)

    assert_not_nil second
    assert folder.join(MARK).exist?
    assert_nil Original::MoveLock.take(MARK)
  ensure
    second&.release
  end

  test "is let go when what it says does not fit on the disk" do
    say = Original::MoveLock.instance_method(:say)
    Original::MoveLock.define_method(:say) { |_| raise Errno::ENOSPC }

    assert_raises(Errno::ENOSPC) { Original::MoveLock.take(MARK, leaving: true) }

    assert_empty folder.glob("*")
  ensure
    Original::MoveLock.define_method(:say, say)
  end

  test "has one winner of many at once, over and over" do
    inside, worst = 0, 0
    counting = Mutex.new
    won = 8.times.map do
      Thread.new do
        200.times.count do
          (lock = Original::MoveLock.take(MARK)) && begin
            counting.synchronize { worst = [ worst, inside += 1 ].max }
            Thread.pass
            counting.synchronize { inside -= 1 }
            lock.release || true
          end
        end
      end
    end.sum(&:value)

    assert_equal 1, worst
    assert_operator won, :>, 0
    assert_empty folder.glob("*")
  end

  test "sweeps the files of dead holders a day on, and never a live one's" do
    folder.mkpath
    dead, fresh = folder.join("a" * 16), folder.join("b" * 16)
    [ dead, fresh ].each { it.write("saindo") }
    live = Original::MoveLock.take(MARK)
    [ dead, folder.join(MARK) ].each { File.utime(2.days.ago.to_time, 2.days.ago.to_time, it) }

    Original::MoveLock.sweep

    assert_equal [ fresh, folder.join(MARK) ].sort, folder.glob("*").sort
  ensure
    live&.release
  end

  private
    def folder
      Original::Shelf.workroom.join(Original::MoveLock::FOLDER)
    end
end

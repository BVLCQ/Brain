# One question to the extension of a way, asked in a thread of its own: a slow one holds no page for longer than LIMIT, and what it does is
# done with nothing of the request that wanted the answer. Nobody is stopped in the middle (no Timeout), so one that never ends is left behind.
#
# Pages share one answer for a few seconds (`shared`), since each live update draws them again. A press that opens the door asks for its own
# (`afresh`), and never gets what a page was told.
class Phone::Look::Asked
  # Seconds: how long an answer is waited for, how long it is good for, and when one that never came is asked for again.
  LIMIT, GOOD_FOR, AGAIN_AFTER = 5, 3, 60
  # The pages that wait at a time, whatever for, so slow extensions never hold all of the server's threads (3). The next is told at once that
  # nobody knows.
  SEATS = Concurrent::Semaphore.new(2)

  LOCK, SHARED, PRESSED = Mutex.new, {}, {}

  class << self
    # What the block answers, now or a moment ago; nil when it failed or did not come in time. `key` is the extension, and what is asked.
    def shared(key, &) = take(SHARED, key, :good?, &).answer(seats: SEATS)

    def afresh(key, &) = take(PRESSED, key, :lost?, &).answer

    # What pages were told is no longer how things stand: the way was turned on or off.
    def forget
      LOCK.synchronize { SHARED.delete_if { |_, asked| !asked.running? } }
    end

    # Nothing was ever asked: for a test, whose extension answers another thing at once.
    def clear
      LOCK.synchronize { [ SHARED, PRESSED ].each(&:clear) }
    end

    private
      def take(kept, key, still, &)
        LOCK.synchronize { kept[key]&.then { it if it.public_send(still) } || kept[key] = new(key, &) }
      end
  end

  def initialize(key, &asks)
    @key, @started = key, now
    @thread = Thread.new { ask(&asks) }
  end

  def answer(seats: nil)
    wait(seats) if running?
    return if running?

    report
    @said
  end

  def running? = @thread.alive?

  # Asked for a moment ago, or still on its way.
  def good? = running? ? now - @started < AGAIN_AFTER : now - @ended < GOOD_FOR

  # Out of time, and not to be asked again yet: a press a second would leave a thread each.
  def lost? = running? && (now - @started).between?(LIMIT, AGAIN_AFTER)

  private
    # What fails is kept for `report`: the executor would report it as one that nobody handled.
    def ask
      Rails.application.executor.wrap do
        @said = yield
      rescue *Phone::Way::FAILURES => error
        @failed = error
      end
    ensure
      @ended = now
    end

    def wait(seats)
      return if seats && !(seat = seats.try_acquire)

      @thread.join([ @started + LIMIT - now, 0 ].max)
    ensure
      seats.release if seat
    end

    # Once, by whoever hears of it first.
    def report
      failed = LOCK.synchronize { @failed.tap { @failed = nil } }
      Rails.error.report(failed, handled: true, context: { phone_way: @key.first }) if failed
    end

    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

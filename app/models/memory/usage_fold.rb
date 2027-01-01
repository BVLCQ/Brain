# The daily fold (P5-09b, spec/05 §7): the memory server keeps its own record of the model calls it made for
# a few days; this folds the days it still holds into Brain's own table (Memory::Usage) before it deletes
# them, so the meter reads the table first and the month survives both Brain being off and the server's short
# retention. It runs once a day, as the system, from config/recurring.yml, and asks the provider only through
# the memory contract (`usage`), one day at a time — it never writes a token the server did not record.
#
# The day's run is at 00:15 in the machine's zone (`fold_today`). When that is missed — the computer asleep, Brain
# closed, the server not answering, a day whose clock skips 00:15 — the look every 5 minutes, and the one at each
# start, runs it as soon as it can (`catch_up`). Either way the day is folded once: the two share a lock, and a run
# the server answered notes its day.
#
# Every run folds the day that has just closed first, and takes the server's retention window from its
# answer; then it folds every day the server still holds, whole or trimmed, from the oldest day any run has
# proven (the swept-since mark below) — or the window's start, when that is older — up to yesterday. The
# days missed while Brain was off come back with it, as far back as the server still holds them. A proof
# older than the window has expired with the server's deletions: the mark then lifts to the window's begin,
# and the meter says its reading is short. A day is written once: re-running a day
# changes nothing, and a day with no calls writes no rows and is read again, harmlessly, on the next sweep. A
# day read past the reading's cap is not written — its tail may still be there, and a partial day would read
# as whole; the next run folds it whole or the meter says its reading is short.
#
# The server deletes its record as it goes (Hindsight sweeps hourly and drops every call older than its
# retention), and its answer counts the survivors alone: a day whose first minutes fall before that line folds
# as read — what it still holds is real, and tomorrow it is gone — but is no proof, and the run proves nothing
# before the first day it read whole. The reading reaches such a day partially (docs/reports/hindsight.md §3).
class Memory::UsageFold
  MemoryProvider = Brain::Extensions::MemoryProvider

  # When the server keeps everything (no retention named), the window folds a month and its boundary day: the
  # meter reads the calendar month in the machine's zone (B-14), and a fold run just after midnight still has
  # to hold the month that ended.
  WINDOW_DAYS = 32

  # How far back the fold has proven the month's days (Memory::UsageFold.swept_since). A volatile marker (a
  # job's own progress, no event): it lives in the cache, and if the cache loses it the meter only reads more
  # conservatively — the next sweep proves the days again.
  WATERMARK = "memory.usage_fold.swept_since"

  # The machine's day of the last run the server answered. Volatile too (no event): lost, the day's run only reads the
  # server again and changes nothing.
  LAST_RUN = "memory.usage_fold.last_run_on"

  # How long after midnight a day's run counts as missed: its 00:15, and ten minutes to finish.
  MISSED_AFTER = 25.minutes

  LOCK = "usage-fold"

  # How the read fails on the way: the server down, Outbound refusing, the connection refused or reset, a
  # timeout, a closed socket. The run stops and the next one folds what was missed.
  UNREACHABLE = [ Timeout::Error, SystemCallError, SocketError, IOError ].freeze

  class << self
    def fold(now: Current.time, provider: Memory.provider, setup: MemorySetup.current)
      new(now:, provider:, setup:).fold
    end

    # The day's run, unless it already ran: whoever comes second, in this process or another, waits and finds it done.
    def fold_today(now: Current.time)
      Run::Lock.hold_kind(LOCK) { fold(now:) unless Rails.cache.read(LAST_RUN) == now.to_date }
    end

    # The day's run if 00:15 went by without it. A run the server did not answer noted nothing, so it is tried again.
    def catch_up(now: Current.time)
      fold_today(now:) if now >= now.beginning_of_day + MISSED_AFTER
    end

    # The oldest day a fold has proven: every day from it to the run's own yesterday was read or already
    # held. The meter reads this as its proof that the days before the table's oldest row were swept and
    # found empty.
    def swept_since
      Rails.cache.read(WATERMARK)
    end

    def mark_swept(day)
      held = swept_since
      Rails.cache.write(WATERMARK, day) if held.nil? || day < held
    end

    # The one writer that raises the mark, and only to the retention window's begin: the held proof is older
    # than the window — expired with the server's deletions — so it moves up to where the server can still be
    # asked.
    def lift_swept_since(day)
      held = swept_since
      Rails.cache.write(WATERMARK, day) if !held.nil? && day > held
    end

    def forget_swept_since
      Rails.cache.delete(WATERMARK)
    end
  end

  def initialize(now:, provider:, setup:)
    @now, @provider, @setup = now, provider, setup
  end

  # What another server's calls cost is of who runs it (P5-14).
  def fold
    return if @setup.elsewhere? || !folds?

    yesterday_log = fold_day(yesterday)
    if yesterday_log
      retention = yesterday_log.retention_days
      window = window_of(retention)
      held = Memory::UsageFold.swept_since
      sweep = [ held, window.begin ].compact.min
      # The days the run could not read whole — cut by the reading's cap, or trimmed at the head by the server's
      # retention — and the latest of them: the run proves the days after it, and none before.
      unproven = []
      unproven << yesterday unless whole?(yesterday_log, yesterday)
      (sweep...yesterday).each do |day|
        log = fold_day(day)
        unproven << day if log && !whole?(log, day)
      end
      since = unproven.max&.next_day || sweep

      if retention
        # A named retention bounds any proof, proven run or not: a mark older than the window has expired with
        # the server's deletions, and the emptiness it now answers for those days is no proof — so it lifts to
        # the window's begin even on a capped or failing streak, and never sinks below that either, whatever
        # window a re-configured server names. The window's first proof starts where the run read whole: its
        # begin day may have lost its head to the server's sweep, and is no proof. The meter reads the mark and
        # says its reading is short, never claiming the lost days whole.
        Memory::UsageFold.lift_swept_since(window.begin)
        Memory::UsageFold.mark_swept(since) if held.nil? && since <= yesterday
      elsif since <= yesterday
        Memory::UsageFold.mark_swept(since)
      end
    end
    Rails.cache.write(LAST_RUN, @now.to_date)
  rescue MemoryProvider::Unavailable, Brain::Extensions::Refused, Outbound::Refused, *UNREACHABLE => error
    Rails.error.report(error, handled: true, context: { usage_fold: true })
  end

  private
    def folds?
      provider_class&.respond_to?(:usage) || false
    end

    # Whether the day was read whole: every page the server still holds of it, and nothing of it trimmed away
    # before the reading. A day already held as the table's rows is whole.
    def whole?(log, day)
      log.whole?(period_of(day), now: @now)
    end

    # One day into the table: skipped when it is already there, otherwise read and written once when the
    # server answered every page it still holds of the day — a day the server trimmed at its head is written
    # as read, minus the calls it deleted, though it is no proof (the log reads partial); a day cut by the
    # reading's cap is not written, as its tail may still be readable. A day with no calls writes no rows, so
    # it reads again on the next sweep and stays a no-op. The log comes back for its retention days; nil when
    # the day needed no reading.
    def fold_day(day)
      return nil if Memory::Usage.exists?(source: "server", day: day)

      log = provider_class.usage(period: period_of(day), setup: @setup.snapshot)
      raise MemoryProvider::Unavailable, "#{provider_class} answered a #{log.class} to usage" unless log.is_a?(MemoryProvider::UsageLog)

      Memory::Usage.record_server_day(day, log.rows, at: @now) if log.complete
      log
    end

    # The window's range, read in `fold`: everything the server names as its retention window — or a month
    # and its boundary day when it keeps everything — minned there with everything any earlier run has
    # proven, whichever is older.
    def window_of(retention_days)
      ((@now.beginning_of_day - (retention_days || WINDOW_DAYS).days).to_date)...yesterday
    end

    # The day's window as instants, in the machine's zone: from its first moment to the next day's. It is reached from
    # noon, which every day has: where the clock changes at midnight, a day can begin at 01:00, and carrying that hour
    # to the days around it would move an hour of calls between them.
    def period_of(day)
      noon = @now.change(hour: 12) - (@now.to_date - day).days
      noon.beginning_of_day...(noon + 1.day).beginning_of_day
    end

    def yesterday
      (@now - 1.day).to_date
    end

    def provider_class
      @provider_class ||= Memory::Provider.of(@provider)
    end
end

# The daily fold (P5-09b, spec/05 §7): the memory server keeps its own record of the model calls it made for
# a few days; this folds the days it still holds into Brain's own table (Memory::Usage) before it deletes
# them, so the meter reads the table first and the month survives both Brain being off and the server's short
# retention. It runs once a day, as the system, from config/recurring.yml, and asks the provider only through
# the memory contract (`usage`), one day at a time — it never writes a token the server did not record.
#
# Every run folds the day that has just closed first, and takes the server's retention window from its
# answer; then it folds every complete day from the oldest day any run has proven (the swept-since mark
# below) — or the window's start, when that is older — up to yesterday. The days missed while Brain was off
# come back with it, as far back as the server still holds them. A proof older than the window has expired
# with the server's deletions: the mark then lifts to the window's begin, and the meter says its reading is
# short. A day is written once: re-running a day
# changes nothing, and a day with no calls writes no rows and is read again, harmlessly, on the next sweep. A
# day read past the reading's cap is not written — its tail may still be there, and a partial day would read
# as whole; the next run folds it whole or the meter says its reading is short.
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

  # How the read fails on the way: the server down, Outbound refusing, the connection refused or reset, a
  # timeout, a closed socket. The run stops and the next one folds what was missed.
  UNREACHABLE = [ Timeout::Error, SystemCallError, SocketError, IOError ].freeze

  class << self
    def fold(now: Current.time, provider: Memory.provider, setup: MemorySetup.current)
      new(now:, provider:, setup:).fold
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

    # The one writer that raises the mark, and only to the retention window's begin: a proven run found the
    # held proof older than the window — expired with the server's deletions — so it moves up to where the
    # server can still be asked.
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

  def fold
    return unless folds?

    yesterday_log = fold_day(yesterday)
    if yesterday_log
      window = window_of(yesterday_log.retention_days)
      held = Memory::UsageFold.swept_since
      sweep = [ held, window.begin ].compact.min
      proven = yesterday_log.complete
      (sweep...yesterday).each do |day|
        log = fold_day(day)
        proven &&= log.nil? || log.complete
      end

      # The mark advances only over days the run proved: read whole, or already held as the table's rows. And
      # a named retention bounds the proof: a mark older than the window has expired — the server deleted
      # those days, so the emptiness it now answers for them is no proof — and lifts to the window's begin;
      # a proven run never sinks it below that either, whatever window a re-configured server names. The
      # meter reads the mark and says its reading is short, never claiming the lost days whole.
      if proven
        if yesterday_log.retention_days
          held ? Memory::UsageFold.lift_swept_since(window.begin) : Memory::UsageFold.mark_swept(window.begin)
        else
          Memory::UsageFold.mark_swept(sweep)
        end
      end
    end
  rescue MemoryProvider::Unavailable, Brain::Extensions::Refused, Outbound::Refused, *UNREACHABLE => error
    Rails.error.report(error, handled: true, context: { usage_fold: true })
  end

  private
    def folds?
      provider_class&.respond_to?(:usage) || false
    end

    # One day into the table: skipped when it is already there, otherwise read whole and written once. A day
    # with no calls writes no rows, so it reads again on the next sweep and stays a no-op. The log comes back
    # for its retention days; nil when the day needed no reading.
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

    # The day's window as instants, in the machine's zone: from @now's own midnight carried back to the day's.
    def period_of(day)
      start = @now.beginning_of_day - (@now.to_date - day).days
      start...start + 1.day
    end

    def yesterday
      (@now - 1.day).to_date
    end

    def provider_class
      @provider_class ||= @provider&.attributes&.fetch(:provider)&.constantize
    end
end

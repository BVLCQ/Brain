# When the routine runs (spec/07 §5; the owner's pick B of `cfg-rotina`): at each time the owner set, in the machine's
# zone, once a day; with no time, before the day's first shift. The schedule looks every few minutes (AutoSync::TickJob,
# config/recurring.yml) and asks `due`: a time whose moment has come, within a grace, starts its round; a time the machine
# slept through is missed, and with catch-up on it runs once, the latest missed one, when the machine wakes. A round the
# schedule starts records the day and the time it stands for, so a later look sees it: a time is covered once a round of
# the day ran for it or for a later one. A round started by hand ("Sincronizar agora") records neither, and covers
# nothing: each time still gets its own round. Nothing runs while Auto-sync is off, or while a round is under way.
class AutoSync::Schedule
  # How late a time may start and still be its own round; past it, the time is missed.
  GRACE = 10.minutes
  # How long before the day's first shift the default round runs, when the owner set no time.
  BEFORE_FIRST_SHIFT = 20.minutes
  # The days `next_round` looks over.
  HORIZON = 7

  attr_reader :settings, :shifts

  # `shifts` are the week's shifts (Shift.ordered), materialised by the caller: the view never queries (STYLE.md).
  def initialize(settings = AutoSync::Settings.current, shifts = Shift.ordered.to_a)
    @settings, @shifts = settings, shifts
  end

  class << self
    # The schedule's look: starts the round that is due now, unless one is at work (Run.at_work). The check and the start
    # hold the kind's lock together (Run::Lock.hold_kind), so a "Sincronizar agora" racing this cannot both pass it: the
    # second starter loses. Answers the run, or nil. It is Brain's own step, never the owner's: the job runs it as the
    # system.
    def tick(now: Current.time, settings: AutoSync::Settings.current, shifts: Shift.ordered.to_a)
      Run::Lock.hold_kind(AutoSync::KIND) do
        return if Run.at_work(AutoSync::KIND) || Brain2::Import.at_work? || Brain2::Switch.at_work?

        if (slot, catch_up = new(settings, shifts).due(now))
          Run.start(AutoSync::KIND.to_sym, arguments: { "date" => now.to_date.iso8601, "slot" => slot, "catch_up" => catch_up }, prov: "sistema")
        end
      end
    end
  end

  # The times a round may start on `date`, in order: the owner's, or before the day's first shift; none on a day with no
  # shift and no time of its own.
  def times_on(date)
    settings.times.any? ? settings.times : Array(before_first_shift(date))
  end

  # The times the day's line shows (Rotina): the owner's on every day, or the default of that weekday; none while off.
  def marks_on(date)
    settings.enabled? ? times_on(date) : []
  end

  # The default time on a weekday: BEFORE_FIRST_SHIFT before its earliest shift ("HH:MM"), or nil with no shift that day.
  def before_first_shift(date)
    if (first = shifts.select { it.weekday == date.cwday }.map(&:start_time).min)
      format("%02d:%02d", *(before_minutes(first).divmod(60)))
    end
  end

  # The default time before the week's earliest shift, whatever day it is on: what Rotina offers to add as a time.
  def before_earliest_shift
    format("%02d:%02d", *(before_minutes(shifts.min_by(&:start_time).start_time).divmod(60))) if shifts.any?
  end

  # The slot a round should start for now, and whether it is a catch-up: [ "HH:MM", catch_up ], or nil.
  def due(now)
    return unless settings.enabled?

    times = times_on(now.to_date)
    return if times.empty?

    covered = covered_time(now.to_date)
    if (time = times.reverse.find { at(now.to_date, it) <= now && now - at(now.to_date, it) <= GRACE }) && (covered.nil? || covered < time)
      [ time, false ]
    elsif settings.catch_up? && (time = times.reverse.find { now - at(now.to_date, it) > GRACE && (covered.nil? || covered < it) })
      [ time, true ]
    end
  end

  # The next round if the settings stay: when it starts, the time it stands for, whether that is the default (before the
  # first shift) and whether it is a catch-up of a missed time. nil when none will (off, or no time and no shift in the
  # horizon). A round due now counts as next.
  Next = Data.define(:at, :time, :default, :catch_up)

  def next_round(now)
    return unless settings.enabled?

    if (slot, catch_up = due(now))
      return Next.new(at: now, time: slot, default: settings.times.exclude?(slot), catch_up:)
    end

    (0..HORIZON).each do |days|
      date = now.to_date + days
      times_on(date).each do |time|
        starts = at(date, time)
        return Next.new(at: starts, time:, default: settings.times.exclude?(time), catch_up: false) if starts > now
      end
    end
    nil
  end

  # The latest time a round of the day ran for: what a scheduled or catch-up round records as its slot ("HH:MM"), or nil.
  def covered_time(date)
    Run.where(kind: AutoSync::KIND).where("json_extract(arguments, '$.date') = ?", date.iso8601).maximum(Arel.sql("json_extract(arguments, '$.slot')"))
  end

  # A time on a date, in the machine's zone (B-14).
  def at(date, time)
    Current.zone.parse("#{date.iso8601} #{time}")
  end

  # A time "HH:MM" as minutes after midnight.
  def minutes_of(time)
    hours, minutes = time.split(":").map(&:to_i)
    hours * 60 + minutes
  end

  private
    # The minutes after midnight of a round that runs BEFORE_FIRST_SHIFT before a shift starting at `start_time`, never
    # before the day itself.
    def before_minutes(start_time)
      [ minutes_of(start_time) - BEFORE_FIRST_SHIFT / 60, 0 ].max
    end
end

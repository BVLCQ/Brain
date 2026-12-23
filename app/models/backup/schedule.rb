# When the weekly copy is made (C-11, spec/06 §6): on the owner's day and time, in the machine's zone. The look runs every five
# minutes (Backup::TickJob, config/recurring.yml) and asks whether that hour passed with no copy made since, so a computer
# that slept through it makes the copy when it wakes, once. Auto-sync's backup step asks the same question and nothing more.
# The door `backup` is the switch; while it is off nothing is ever due.
class Backup::Schedule
  # After a copy that did not end, the next look that may try again: a full disk or an unplugged one is not tried all day.
  RETRY = 24.hours
  # A weekly copy older than this is late.
  LATE = 8.days

  attr_reader :settings

  def initialize(settings: Backup::Settings.current, door: Backup.weekly_door)
    @settings, @door = settings, door
  end

  class << self
    # The look: starts the weekly copy when it is due and none is under way, and clears what copies cut short left behind.
    # Brain's own step (the system), never the owner's. Answers the run, or nil.
    def tick(now: Current.time, schedule: new)
      Run::Lock.hold_kind(Backup::KIND) do
        next if Backup.active_run

        folder = Backup::Folder.current(schedule.settings)
        Backup::Shelf.new(folder).sweep
        Backup.start(why: Backup::WEEKLY, folder:, prov: "sistema") if schedule.due?(now)
      end
    end
  end

  def on? = @door.present?

  # The owner's hour passed since he set it, no copy was made after it, and none was tried in the last day.
  def due?(now)
    return false unless on? && (slot = last_slot(now)) && slot >= set_at

    runs = Run.where(kind: Backup::KIND, created_at: slot..)
    runs.where(status: Run::STATUSES[:succeeded]).none? && runs.where(created_at: (now - RETRY)..).none?
  end

  # The owner's last hour up to now, and his next one.
  def last_slot(now) = slots(now, (0..7).map { now.to_date - it }).find { it <= now }
  def next_slot(now) = slots(now, (0..7).map { now.to_date + it }).find { it > now }

  # When the next weekly copy starts, or nil while it is off. One that is due starts at the next look.
  def next_at(now)
    if on?
      due?(now) ? now : next_slot(now)
    end
  end

  private
    def slots(now, dates)
      dates.select { it.cwday == settings.weekday }.map { Current.zone.parse("#{it.iso8601} #{settings.time}") }
    end

    # When the switch or the hour last changed, whichever is later.
    def set_at
      [ @door.updated_at, (Time.iso8601(settings.since) if settings.since) ].compact.max
    rescue ArgumentError
      @door.updated_at
    end
end

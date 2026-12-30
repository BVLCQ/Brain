# When the weekly copy is made (C-11, spec/06 §6): on the owner's day and time, in the machine's zone. The look runs every five
# minutes (Backup::TickJob, config/recurring.yml) and asks whether that hour passed with no copy made since, so a computer
# that slept through it makes the copy when it wakes, once. Auto-sync's backup step asks the same question and nothing more.
# The door `backup` is the switch; while it is off nothing is ever due.
class Backup::Schedule
  # After a copy that did not end, the next look that may try again: a full disk or an unplugged one is not tried all day.
  RETRY = 24.hours
  # A weekly copy older than this is late.
  LATE = 8.days
  # How many of the last copies' folders the look clears.
  LOOK_BACK = 50

  attr_reader :settings

  def initialize(settings: Backup::Settings.current, door: Backup.weekly_door)
    @settings, @door = settings, door
  end

  class << self
    # The look: starts the weekly copy when it is due and none is under way, and clears what copies cut short left behind.
    # Brain's own step (the system), never the owner's. Answers the run, or nil.
    def tick(now: Current.time, schedule: new)
      Run::Lock.hold_kind(Backup::KIND) do
        Backup::Restore::Outcome.ask_again
        next if Backup::Restore::Packages.start_again
        Backup::Restore::Outcome.settle
        next if Run.at_work(Backup::KIND) || Backup::Restore.under_way? || Brain2::Import.at_work? || Brain2::Switch.at_work?

        folder = Backup::Folder.current(schedule.settings)
        sweep(folder)
        Backup.start(why: Backup::WEEKLY, folder:, prov: "sistema") if schedule.due?(now)
      end
    end

    private
      # The folder of now and those the last copies went to: a copy canceled before the owner changed the folder left its
      # half in the old one.
      def sweep(folder)
        before = Run.where(kind: Backup::KIND).order(id: :desc).limit(LOOK_BACK).filter_map { it.arguments["folder"] }
        [ folder.to_s, *before ].uniq.each do |path|
          Backup::Shelf.new(Backup::Folder.new(path)).sweep if File.directory?(path) && File.realpath(path) == path
        rescue SystemCallError, Backup::Refused => error
          Rails.logger.warn("backup sweep: #{error.class}")
        end
      end
  end

  def on? = @door.present?

  # The owner's hour passed since he set it with no copy made after it in his folder, or his folder is a new one that has none
  # yet; and none was tried there in the last day. A run dated ahead of the clock says nothing.
  def due?(now)
    return false unless on?

    here = runs.where("json_extract(arguments, '$.folder') = ?", Backup::Folder.current(settings).to_s).where(created_at: ..(now + Backup::AHEAD))
    return false if here.exists?(created_at: (now - RETRY)..)

    made = here.where(status: Run::STATUSES[:succeeded])
    slot = last_slot(now)
    (slot && slot >= set_at && !made.exists?(created_at: slot..)) || (made.none? && runs.exists?(status: Run::STATUSES[:succeeded]))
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
    def runs = Run.where(kind: Backup::KIND)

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

# How the owner stands (the first question of whoever opens the page: "estou protegido?"): his last copy, whether it is
# late, and when the next one comes. Configurações › Backup, Saúde and Visão geral say the same from it.
class Backup::Standing
  attr_reader :shelf, :schedule, :now

  def initialize(now: Current.time)
    @now, @schedule = now, Backup::Schedule.new
    @shelf = Backup::Shelf.new(Backup::Folder.current(@schedule.settings))
  end

  def folder = shelf.folder
  def copies = shelf.copies
  # One a cloud keeps away from this disk still counts: it is a copy, only not readable now.
  def last = shelf.newest || copies.find { it.cloud? && it.moment }
  def weekly? = schedule.on?
  def next_at = schedule.next_at(now)

  # The weekly copy is on and the last one is older than a week and a day.
  def late?
    weekly? && last.present? && now - last.moment > Backup::Schedule::LATE
  end

  # The last job stopped on an error, or stopped halfway, and no copy came after it.
  def failed_run
    run = Backup.last_run
    run if run && (run.failed? || run.interrupted?) && (last.nil? || last.moment < run.created_at)
  end

  # How many of the copies are this Brain's own, which are the ones it counts and takes away.
  def kept = copies.count(&:own?)

  # Days since the last copy, by the calendar.
  def age
    (now.in_time_zone(Current.zone).to_date - last.moment.in_time_zone(Current.zone).to_date).to_i.clamp(0..) if last
  end
end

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
  def last = shelf.newest || copies.find { it.cloud? && it.moment && !it.ahead?(now) }
  # The last copy misses originals Brain had lost by then, and the newest one that has them all, if any is left.
  def incomplete? = last.present? && last.incomplete.positive?
  def last_whole = shelf.newest_whole
  # An old copy that stays for documents Brain does not have whole: how many, the first names, and whether it was read back.
  Spared = Data.define(:count, :names, :read)
  NAMED = 3

  # Those copies by name, as the last copy made here left them (Backup::Steps#prune). A document the owner deleted since is
  # not named; with none left there is nothing to say, and the next copy lets it go.
  def spared
    @spared ||= last_pruning.slice(*copies.map(&:name)).filter_map do |name, held|
      documents = ActiveStorage::Blob.where(id: held["documents"])
      count = documents.count
      [ name, Spared.new(count:, names: documents.order(:id).limit(NAMED).map { it.filename.to_s }, read: held["read"]) ] if count.positive?
    end.to_h
  end

  # Copies whose list a cloud keeps away: they count for nothing, and Brain does not delete them.
  def away = copies.count(&:cloud?)
  def leftovers = shelf.leftovers
  def door = @door ||= Backup.door_setting
  # Switched on, and the folder is not the one the owner said yes to.
  def awaiting_consent? = !!door&.consent_void?
  # The same, with no record of what he said yes to: a switch turned on before consents were kept.
  def consent_unregistered? = awaiting_consent? && !door.consent_changed?

  # The weekly copy is off by somebody's hand that was not the owner's, his own words relayed aside.
  def turned_off_by_another?
    return false if door.nil? || door.enabled

    off = Event.where(eventable: door, action: "door_setting_disabled").order(:id).last
    off.present? && off.presence != "owner" && off.quote.blank?
  end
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

  private
    def last_pruning
      Run.where(kind: Backup::KIND).where("json_extract(arguments, '$.spared') IS NOT NULL AND json_extract(arguments, '$.folder') = ?", folder.to_s)
        .order(:id).last&.arguments.to_h.fetch("spared", {})
    end
end

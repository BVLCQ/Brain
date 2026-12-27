# How the owner stands (the first question of whoever opens the page: "estou protegido?"): his last copy, whether it is
# late, and when the next one comes. Configurações › Backup, Saúde and Visão geral say the same from it.
class Backup::Standing
  attr_reader :shelf, :schedule, :now

  # The backups that looked at the old copies of a folder, the last one last.
  def self.pruned_in(folder)
    Run.where(kind: Backup::KIND).where("json_extract(arguments, '$.spared') IS NOT NULL AND json_extract(arguments, '$.folder') = ?", folder).order(:id)
  end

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
  # What an old copy stays for: the documents it has as they came in, those it only has the last version of, the declarative
  # extensions' packages, by name, those it stays for only until the next backup, and whether it was read back.
  Spared = Data.define(:documents, :versions, :packages, :last_call, :read) do
    def for_packages_alone? = documents.count + versions.count == 0
  end
  # How many documents, and the first names.
  Named = Data.define(:count, :names)

  # Those copies by name, as the last copy made here left them (Backup::Steps#prune): it is said of then, since only the next
  # copy looks at the documents again. One the owner deleted since is not named; with none left there is nothing to say, and
  # the next copy lets it go.
  def spared
    @spared ||= last_pruning.slice(*copies.map(&:name)).filter_map do |name, held|
      documents, versions = held.values_at("documents", "versions").map { named(it) }
      packages, last_call = held.values_at("packages", "last_call").map(&:to_a)
      [ name, Spared.new(documents:, versions:, packages:, last_call:, read: held["read"]) ] if documents.count + versions.count + packages.size + last_call.size > 0
    end.to_h
  end

  # The copies newer than the Brain a restore put in place, by name, with its date: they stay until the owner deletes them.
  def newer = @newer ||= Backup::Restore.newer_copies.slice(*copies.map(&:name))
  def newer_bytes = copies.select { newer.key?(it.name) }.sum { it.bytes.to_i }

  # How many stay beyond his number: for a document or a package, newer than that Brain, or the last one made before a restore that did not
  # go on. The next copy takes the older of those, so they are not said to stay.
  def beyond
    tries, counted = shelf.own.partition { it.why == Backup::BEFORE_RESTORE }
    held, others = tries.partition { newer.key?(it.name) }
    (held + others.first(1) + shelf.own.select { spared.key?(it.name) } + counted.drop(schedule.settings.keep).select { newer.key?(it.name) }).uniq.size
  end

  # How many stay for documents, or for packages alone, and the space they take.
  def spared_size(for_packages:)
    names = spared.select { |_, held| held.last_call.empty? && held.for_packages_alone? == for_packages }.keys
    [ names.size, copies.select { names.include?(it.name) }.sum { it.bytes.to_i } ]
  end

  # Copies whose list a cloud keeps away: they count for nothing, and Brain does not delete them.
  def away = copies.count(&:cloud?)
  def leftovers = shelf.leftovers
  def door = @door ||= Backup.door_setting
  # Switched on, and the folder is not the one the owner said yes to.
  def awaiting_consent? = !!door&.consent_void?
  # The same, with no record of what he said yes to: a switch turned on before consents were kept.
  def consent_unregistered? = awaiting_consent? && !door.consent_changed?

  # The weekly copy is off by somebody's hand that was not the owner's (Event#by_owner?). A restore keeps off what he turned off.
  def turned_off_by_another?
    return false if door.nil? || door.enabled

    off = Event.where(eventable: door, action: "door_setting_disabled").order(:id).last
    off.present? && !off.by_owner? && off.source != Backup::Restore::Closing::SOURCE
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
    def named(ids)
      documents = ActiveStorage::Blob.where(id: ids)
      Named.new(count: documents.count, names: documents.order(:id).limit(Backup::NAMED).map { it.filename.to_s })
    end

    def last_pruning = self.class.pruned_in(folder.to_s).last&.arguments.to_h.fetch("spared", {})
end

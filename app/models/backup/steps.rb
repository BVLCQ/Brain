# The steps of a copy's live job, each a stage of the work with the words it ends with (Backup.define). The folder is judged
# again before each one: it is still the one the owner has set, and it still takes a copy. What stops a step is said in his
# words, never with a path or the system's own message (L-07), which goes to the log.
class Backup::Steps
  REASONS = {
    disk_full: [ Errno::ENOSPC, Errno::EDQUOT, SQLite3::FullException ],
    folder_read_only: [ Errno::EACCES, Errno::EPERM, Errno::EROFS, SQLite3::ReadOnlyException, SQLite3::CantOpenException ],
    database_damaged: [ SQLite3::CorruptException, SQLite3::NotADatabaseException ],
    database_busy: [ SQLite3::BusyException, SQLite3::LockedException ],
    folder_missing: [ Errno::ENOENT, Errno::ENOTDIR ],
    disk_failed: [ SystemCallError, IOError, SQLite3::Exception ]
  }.freeze

  def initialize(run)
    @run = run
  end

  def database
    speak { through(:database) && nil }
  end

  def files
    speak do
      report = through(:files)["files"]
      next if report.nil?

      count = report["entries"].size
      lost = report["missing"].size + report["changed"].size
      if lost.positive?
        raise Run::Warning, I18n.t("backups.steps.files_left", count: lost, names: Backup.in_words(work.names_of(report["missing"] + report["changed"]), lost))
      end

      I18n.t("backups.steps.files", count:)
    end
  end

  def events
    speak { through(:events).dig("database", "events", "count")&.then { |count| I18n.t("backups.steps.events", count:) } }
  end

  def settings
    speak { through(:settings) && nil }
  end

  def manifest
    speak { through(:manifest) && nil }
  end

  def check
    speak { through(:check) && I18n.t("backups.steps.check") }
  end

  # The copy takes its place, and the older ones past the owner's number go.
  def shelve
    speak do
      copy = work.shelve
      size = ActiveSupport::NumberHelper.number_to_human_size(copy.bytes, locale: :"pt-BR")
      done = I18n.t("backups.steps.shelve", size:)
      pruned = prune(copy)
      gone = (I18n.t("backups.steps.pruned", count: pruned.removed) if pruned&.removed.to_i.positive?)
      said = [ done, gone, *what_stayed(pruned) ].compact.join(" ")
      raise Run::Warning, said if pruned.nil? || pruned.kept.positive? || pruned.stuck.any?

      said
    end
  end

  private
    attr_reader :run

    def through(stage) = work.through(stage)

    def work
      @work ||= Backup::Work.new(folder:, token: run.arguments.fetch("token"), why: run.arguments.fetch("why"))
    end

    # The folder the run was started for, while it is still the owner's.
    def folder
      @folder ||= begin
        current = Backup::Folder.current
        leave_the_old_folder unless current.to_s == run.arguments["folder"]
        current.prepare
      end
    end

    # The owner chose another folder while this ran: what it left half made goes, and the next copy starts there.
    def leave_the_old_folder
      Backup::Work.new(folder: Backup::Folder.new(run.arguments["folder"]), token: run.arguments["token"], why: run.arguments["why"]).discard
      raise Backup::Refused, :folder_changed
    end

    # A new copy is good whatever happens to the older ones: nil when they could not be taken away. The run keeps which ones
    # stay for a document, for the page (Backup::Standing#spared).
    def prune(copy)
      pruned = Run::Lock.hold_kind(Backup::Shelf::LOCK) do
        Backup::Shelf.new(folder).prune(keep: Backup::Settings.current.keep, latest: copy, latest_read: work.read_back?)
      end
      run.update!(arguments: run.arguments.merge("spared" => pruned.spared.to_h { [ it.copy.name, it.to_h.slice(:documents, :versions, :read).stringify_keys ] }))
      pruned
    rescue SystemCallError, SQLite3::Exception => error
      Rails.error.report(error, handled: true, context: { run: run.id })
      nil
    end

    def what_stayed(pruned)
      return [ I18n.t("backups.steps.prune_failed") ] if pruned.nil?

      [ (I18n.t("backups.steps.older_stay", count: pruned.kept) if pruned.kept.positive?),
        (I18n.t("backups.steps.spared", count: pruned.spared.size) if pruned.spared.any?),
        (I18n.t("backups.steps.stuck", count: pruned.stuck.size, names: pruned.stuck.to_sentence) if pruned.stuck.any?) ]
    end

    # A copy canceled while a step worked takes what it left with it; one canceled between two steps waits for the look
    # (Backup::Schedule.tick). What went wrong is logged by its kind alone: the system's message carries the path, and so a
    # document's name.
    def speak
      yield.tap { work.discard if run.class.where(id: run.id, status: Run::STATUSES[:canceled]).exists? }
    rescue Backup::Refused => refused
      Rails.logger.warn("backup run #{run.id}: #{refused.reason} #{refused.details[:what]}")
      raise Run::Failure, refused.message
    rescue SystemCallError, IOError, SQLite3::Exception => error
      Rails.logger.warn("backup run #{run.id}: #{error.class}")
      raise Run::Failure, Backup::Refused.new(reason_of(error)).message
    end

    # A file that is not there says the folder went only when it did: an unplugged disk, not a passing fault of one.
    def reason_of(error)
      reason = REASONS.find { |_, classes| classes.any? { error.is_a?(it) } }.first
      reason == :folder_missing && File.directory?(run.arguments["folder"].to_s) ? :disk_failed : reason
    end
end

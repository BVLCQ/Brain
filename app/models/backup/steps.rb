# The steps of a copy's live job, each a stage of the work with the words it ends with (Backup.define). The folder is judged
# again before each one: it is still the one the owner has set, and it still takes a copy. What stops a step is said in his
# words, never with a path or the system's own message (L-07), which goes to the log.
class Backup::Steps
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

  # The setup, and the declarative extensions' packages with it.
  def settings
    speak do
      report = through(:packages)["packages"]
      next if report.nil?

      names, left = report.values_at("names", "left")
      raise Run::Warning, I18n.t("backups.steps.packages_left", count: left.size, names: Backup.in_words(left.first(Backup::NAMED), left.size)) if left.any?

      I18n.t("backups.steps.packages", count: names.size) if names.any?
    end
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
      raise Run::Warning, said if pruned.nil? || pruned.kept.positive? || pruned.stuck.any? || pruned.lost.any? || pruned.spared.any? { it.last_call.any? }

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
        refuse_beside_a_restore
        current = Backup::Folder.current
        leave_the_old_folder unless current.to_s == run.arguments["folder"]
        current.prepare
      end
    end

    # However this run came to be at work (new, weekly, tried again, taken up). The kind's lock makes one see the other: this
    # run says it is running before its step begins, and a restore that starts looks for one under the same lock.
    def refuse_beside_a_restore
      Run::Lock.hold_kind(Backup::KIND) { raise Backup::Refused, :restoring if Backup::Restore.under_way? }
    end

    # The owner chose another folder while this ran: what it left half made goes, and the next copy starts there.
    def leave_the_old_folder
      Backup::Work.new(folder: Backup::Folder.new(run.arguments["folder"]), token: run.arguments["token"], why: run.arguments["why"]).discard
      raise Backup::Refused, :folder_changed
    end

    # A new copy is good whatever happens to the older ones: nil when they could not be taken away. The run keeps which ones
    # stay for a document or a package, for the page (Backup::Standing#spared).
    def prune(copy)
      pruned = Run::Lock.hold_kind(Backup::Shelf::LOCK) do
        Backup::Shelf.new(folder).prune(keep: Backup::Settings.current.keep, latest: copy, latest_read: work.read_back?, warned:)
      end
      run.update!(arguments: run.arguments.merge("spared" => pruned.spared.to_h { [ it.copy.name, it.to_h.slice(:documents, :versions, :packages, :last_call, :read).stringify_keys ] }))
      pruned
    rescue SystemCallError, SQLite3::Exception => error
      Rails.error.report(error, handled: true, context: { run: run.id })
      nil
    end

    # The packages the backup before this one said would go with this.
    def warned
      Backup::Standing.pruned_in(run.arguments["folder"]).where.not(id: run.id).last&.arguments.to_h["spared"].to_h.values.flat_map { it["last_call"].to_a }
    end

    def what_stayed(pruned)
      return [ I18n.t("backups.steps.prune_failed") ] if pruned.nil?

      [ (I18n.t("backups.steps.older_stay", count: pruned.kept) if pruned.kept.positive?),
        *spared_for(pruned.spared),
        packages_said("package_last", pruned.spared.flat_map(&:last_call)), packages_said("package_gone", pruned.lost),
        (I18n.t("backups.steps.stuck", count: pruned.stuck.size, names: pruned.stuck.to_sentence) if pruned.stuck.any?) ]
    end

    def spared_for(spared)
      documents, packages = spared.reject { it.last_call.any? }.partition { it.documents.any? || it.versions.any? }
      [ (I18n.t("backups.steps.spared", count: documents.size) if documents.any?), (I18n.t("backups.steps.spared_packages", count: packages.size) if packages.any?) ]
    end

    def packages_said(key, names) = (I18n.t("backups.steps.#{key}", count: names.size, names: Backup.in_words(names, names.size)) if names.any?)

    # A copy canceled while a step worked takes what it left with it; one canceled between two steps waits for the look
    # (Backup::Schedule.tick). What went wrong is logged by its kind alone: the system's message carries the path, and so a
    # document's name.
    def speak
      yield.tap { work.discard if run.class.where(id: run.id, status: Run::STATUSES[:canceled]).exists? }
    rescue *Backup::Trouble::ERRORS => error
      reason = Backup::Trouble.of(error, folder: run.arguments["folder"])
      refused = error.is_a?(Backup::Refused) && error.reason == reason ? error : Backup::Refused.new(reason)
      Rails.logger.warn("backup run #{run.id}: #{reason} #{error.is_a?(Backup::Refused) ? error.details[:what] : error.class}")
      raise Run::Failure, refused.message
    end
end

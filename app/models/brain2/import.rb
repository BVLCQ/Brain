# Bringing a Brain 2 instance in from Brain's own page (C-07, O-04, P9-01b; spec/09 §3): the owner types the folder, reads what
# is there, and his yes, bound to what he read, starts a live job that imports it in one transaction. The extension that is on
# and registers `instance_import` does the reading; this holds who may, when, what is kept of a crash, and the report.
#
# It writes into this Brain, and only while it has no record of his: Brain 2's data is never mixed with what is here (C-08). For a Brain
# that has records, an installed one makes another beside and switches (Backup::Restore::FromImport).
class Brain2::Import
  KIND = "brain2_import"
  # The fields whose values Brain has a list of, or needs: which one does not fit is said by its name (`imports.fields`), never by what it holds.
  FIELDS = %w[ list priority status kind recurrence title name text summary ].freeze
  MODELS = -> { [ Person, Profile, Shift, Source, Area, Goal, Task, Decision, Win, Proposal, Question, Original ] }

  class << self
    # The importer of the extension that is on, or nil: with none there is no page, no way in and no report. The demo and the
    # preview have none: his Brain 2 is no part of either.
    def importer = entry&.attributes&.fetch(:with)&.constantize

    # The extension it is of.
    def importer_name = entry&.extension

    # What it answers to a question of its folder (what is there, its keys, its goals): as itself, and writing nothing here.
    def asking = Brain::Extensions.asking(importer_name) { yield importer }

    # Whether what he asks for now puts a Brain made anew in the place of this one, whole, which is kept.
    def replaces? = records? && Backup::Restore.availability.call

    # Whether this Brain holds a record already, his, an agent's or an extension's.
    def records?
      types = Brain::Extensions.registry.entries(:record_type).map { it.attributes[:model].constantize }.uniq
      [ *MODELS.call, *types ].any?(&:exists?) || Event.where("action LIKE 'v2\\_%' ESCAPE '\\'").exists?
    end

    # What is in the folder he typed, in counts, with its real address: nothing is written, there or here.
    def look(typed)
      refuse :extension_off unless importer
      at(typed) do |address|
        found = asking { it.look(address) }
        refuse_without_room found["bytes"]
        { "folder" => address, "found" => found }
      end
    end

    # The block's answer for the real address of the folder he typed, whose disk may go away meanwhile.
    def at(typed)
      yield LocalFolder.address(typed) { refuse(it) } || refuse(:folder_blank)
    rescue SystemCallError
      refuse :folder_gone
    end

    def start(folder:, found:)
      refuse :has_records if records?

      Run.start(KIND, arguments: { "folder" => folder, "fingerprint" => found["fingerprint"], "bytes" => found["bytes"] }, prov: "declarado", source: "painel")
    end

    # What an import may not work beside, in words, or nil: each of them copies, replaces or writes what the import is writing.
    def busy(but: nil)
      reason = if Run.at_work(KIND, but:) then :running
      elsif Run.at_work(Brain2::Switch::KINDS, but:) then :switching
      elsif Run.at_work(Backup::KIND) then :copying
      elsif Backup::Restore.under_way? || Backup::Restore.unsettled? then :restoring
      elsif Update.job.running? || Update.job.unsettled? then :updating
      elsif Run.at_work([ Export::Drive::RUN, Doors::Calendar::Sending::RUN, *Doors::Folder::Sending::TOGETHER ]) then :sending
      elsif Run.at_work(AutoSync::KIND) then :syncing
      end
      I18n.t(reason, scope: "imports.refusals") if reason
    end

    def at_work? = Run.at_work(KIND).present?

    # Whether a Brain 2 came into this one after that moment: what he read and agreed to until then has none of it.
    def since?(moment) = !!brought_at&.after?(moment)

    # The memory being sent again by his yes to a cost, which is not of what the import brings (`bring`).
    def remaking = (I18n.t("imports.refusals.remaking") if Run.at_work(Memory::Runtime::Kinds::REMAKES))

    def define
      Run.define KIND, as: :owner_act, in_person: true, alone: ->(_arguments, but) { Brain2::Import.busy(but:) || Brain2::Import.remaking } do
        step(:room, idempotent: true) { |run| Brain2::Import.new(run).make_sure }
        step(:bring, idempotent: true) { |run| Brain2::Import.new(run).bring }
        step(:compare, idempotent: true) { |run| Brain2::Import.new(run).compare }
      end
    end

    def last_run = Run.includes(:steps).where(kind: KIND).order(id: :desc).first

    # The report of the import this Brain was made from, or nil. It is on the import's own run, which no command answers.
    def report
      imported_run&.then { Report.new(it.arguments["report"], at: it.updated_at, ended: it.finished?) }
    end

    # The folder it was made from, as it was then: what the switch compares Brain 2 with (Brain2::Switch).
    def origin = imported_run&.arguments&.slice("folder", "fingerprint")

    # "Apagar a cópia", his act (Q-111 A): on record first, since a file deleted does not come back. Answers how many stayed.
    def delete_copy
      copy = Copy.kept or return 0

      imported_run.record_copy_deletion
      copy.delete
    end

    # When the import this Brain was made from ended, in words, or nil when that was before `moment` or never. What went out until then,
    # from Brain 2 or from a Brain this one took the place of, to somewhere Brain does not see, is there and is not on record here.
    def came_since(moment)
      at = report&.at
      at.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M") if at && (moment.nil? || at >= moment)
    end

    # Takes away what an import a crash cut left: the files no record names, and the copy no report keeps. When a worker starts, and
    # before one begins again.
    def sweep
      Journal.all.each { it.sweep unless it.held? }
      Copy.sweep
    end

    # Which field of a record does not fit, in his words, or nil.
    def unfit_field(record)
      record.errors.attribute_names.map(&:to_s).find { it.in?(FIELDS) }&.then { I18n.t(it, scope: "imports.fields") }
    end

    def refuse(reason, **values)
      raise Brain::Error::Validation.new(I18n.t(reason, scope: "imports.refusals", **values), field: "folder")
    end

    def refuse_without_room(bytes)
      free, needed = Health::Checks.machine.free_bytes, room_for(bytes)
      refuse :no_room, needed: size(needed), free: size(free) if free && free < needed
    end

    # The files, and as much again in small for the records and SQLite's own.
    def room_for(bytes) = (bytes * 1.1).ceil + 50.megabytes

    private
      # When his records came. The run is written again after that (`compare`), and a report from before this was kept has only that.
      def brought_at = imported_run&.then { |run| run.arguments.dig("report", "brought_at")&.then { Time.iso8601(it) } || run.updated_at }

      def imported_run = Run.where(kind: KIND).where("json_extract(arguments, '$.report') IS NOT NULL").order(id: :desc).first
      def entry = (Brain::Extensions.slots(:instance_import).first unless Demo.for_show?)

      def size(bytes) = ActiveSupport::NumberHelper.number_to_human_size(bytes, precision: 2)
  end

  def initialize(run)
    @run = run
  end

  # Before anything is read: what a crash left is gone, this Brain has no record, and the disk still has the room.
  def make_sure
    self.class.sweep
    in_words do
      self.class.refuse :has_records if self.class.records?
      self.class.refuse_without_room @run.arguments["bytes"].to_i
    end
  end

  # The import and its report are one transaction, so there are both or neither, and a run taken up again after a crash finds
  # either nothing, and imports, or its report, and is done. His yes to the LLM ends with it: he gave it to a cost that had none of this in it
  # (Q-145, Memory::Agreement), so what came is kept whole until he says it again.
  def bring
    return if imported?

    in_words do
      importer = self.class.importer || self.class.refuse(:extension_off)
      Journal.of(@run).keep do
        importer.bring(@run.arguments["folder"], fingerprint: @run.arguments["fingerprint"]) do |result|
          Memory::Agreement.withdraw
          @run.record_import(Report.of(result, folder: File.basename(@run.arguments["folder"])).merge("brought_at" => Time.current.iso8601(6)))
        end
      end
    end
    nil
  end

  # Beside Brain's, the goals' numbers as Brain 2 works them out (Q-111 A). His records are here already, whatever comes of this. The
  # copy it runs on stays only when the import does not match, or his folder changed meanwhile.
  def compare
    report = @run.reload.arguments["report"]
    return if report.key?("brain2")

    copy = Copy.make
    Comparison.new(copy, folder: @run.arguments["folder"], fingerprint: @run.arguments["fingerprint"], day: report["day"]).call do |told|
      stays = Report.new(report.merge("brain2" => told), at: nil).verdict.in?(%w[ differs altered ])
      @run.record_import(report.merge("brain2" => told, "copy" => (copy.name if stays)))
      stays
    end
    nil
  end

  private
    def imported? = @run.reload.arguments.key?("report")

    # Why it stopped, always with what became of his data: nothing of it is here.
    def in_words
      yield
    rescue Brain::Extensions::Refused, Brain::Error => refusal
      stop refusal.message
    rescue Brain::DiskRefusal => error
      stop I18n.t("imports.failures.disk"), error
    rescue ActiveRecord::RecordInvalid => invalid
      stop unfit(invalid.record), invalid
    rescue StandardError => error
      stop I18n.t("imports.failures.unexpected"), error
    end

    # By its code, never by its title: a run's messages answer an agent too.
    def unfit(record)
      code = %i[ code slug key target_code node_code ].lazy.filter_map { record.try(it).presence }.first
      field = self.class.unfit_field(record)
      return I18n.t("imports.failures.record_unnamed") unless code

      field ? I18n.t("imports.failures.record_field", code:, field:) : I18n.t("imports.failures.record", code:)
    end

    def stop(words, error = nil)
      # By its kind and where alone: the system's own message carries the path, and so a document's name.
      Rails.logger.warn("import run #{@run.id}: #{error.class} #{Rails.backtrace_cleaner.clean(Array(error.backtrace)).first}") if error
      return if imported?

      raise Run::Failure, "#{words} #{I18n.t("imports.failures.nothing_kept")}"
    end
end

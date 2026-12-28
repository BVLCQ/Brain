# A Brain made anew from the owner's Brain 2 (P9-01c, spec/09 §3), for one that already has records: it takes this one's place whole,
# as a copy would, and nothing of the two is mixed (C-08).
#
# A process of its own makes it, with the new folder for its data (BRAIN_DATA_DIR), so this Brain's databases and files are never
# open there: the empty databases first, then the import P9-01b has, by the same live job, as the owner who asked. Which folder it
# reads goes to it by its standard input, so no list of processes has it.
class Backup::Restore::FromImport < Backup::Restore::Origin
  TIMEOUT = 2.hours

  # Imports into a data folder, and answers what the process said (`build`), or nil when it said nothing.
  class_attribute :builder, default: ->(data_dir, order) {
    out = Brain::Launcher::Runner.new.run(RbConfig.ruby, "bin/rails", "import:beside", chdir: Rails.root, timeout: TIMEOUT, stdin: JSON.generate({ **order, "parent" => Process.pid }),
      env: { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => data_dir.to_s, "BRAIN_CORE_ONLY" => "1", "SOLID_QUEUE_IN_PUMA" => nil }).out
    out.scrub.lines.filter_map { answer_in(it) }.last
  }

  class << self
    # The whole of that process (lib/tasks/import.rake): the import, for as long as somebody waits for it.
    def answer(order)
      watch(order["parent"], Health::Checks.machine.data_dir.join("storage", Backup::Restore::Preparation.primary))
      JSON.generate(build(order))
    end

    # Stops the process once the Brain that asked for it is gone, or the folder it writes in was swept: left alone, it would go on writing
    # his documents where nobody looks any more. The folder itself says nothing, as the next document makes it again, or keeps it from
    # going. The database does: it goes with the sweep, and one made in its place has another number, this one being open here.
    def watch(parent, database, every: 1, stop: -> { exit!(1) })
      own = number_of(database)
      alone = -> { Process.ppid != parent || own.nil? || number_of(database) != own }
      return stop.call if alone.call

      Thread.new do
        sleep every until alone.call
        stop.call
      end
    end

    # The process's own half: the import, in the database that is this process's. Only in a folder this engine is making, only for
    # the owner in person, and the import itself refuses a database that has a record.
    def build(order)
      raise Brain::Error::GateRequired, I18n.t("restores.reasons.not_owner") unless Brain::Updater::Restore::Job.owner?("plan" => order)
      raise ArgumentError, "not a folder a restore is making" unless Health::Checks.machine.data_dir.basename.to_s.match?(Brain::Updater::Restore::Leftovers::MADE)

      run = Current.set(presence: "owner", via: "ui") do
        Extension.turn_on(order["importer"], prov: "declarado", source: "painel")
        Brain2::Import.start(folder: order["folder"], found: order)
      end
      run.execute_now
      { "import" => run.reload.status, "said" => run.steps.find { it.message.present? && it.failed? }&.message }
    rescue Brain::Error, Brain::Extensions::Refused => refusal
      { "import" => "falhou", "said" => refusal.message }
    end

    private
      def number_of(file)
        file.stat.ino
      rescue SystemCallError
        nil
      end

      def answer_in(line)
        JSON.parse(line).then { it if it.is_a?(Hash) && it.key?("import") }
      rescue JSON::ParserError
        nil
      end
  end

  # `import` is what he said yes to: the folder's real address, its fingerprint and its size, and the extension that reads it.
  def initialize(import, by: nil)
    @import, @by = import, by
  end

  # No day: the copies there are were all made by another Brain than this one, so all of them stay (Preparation#keep_today).
  def moment = nil
  def plan = @plan ||= { "import" => @import, "at" => I18n.t("imports.replace.at", at: local(Time.current)) }
  def bytes = Brain2::Import.room_for(@import["bytes"])

  # His folder, looked at once more: it is the one he read of, whole.
  def check
    said = Brain2::Import.look(@import["folder"])
    raise Brain::Extensions::Refused.new(:import_folder_changed, field: "folder") unless said["found"]["fingerprint"] == @import["fingerprint"]
  rescue Brain::Error, Brain::Extensions::Refused => refusal
    stop refusal.message
  end

  def write(storage:, files:, primary:)
    files.mkpath(mode: 0o700)
    refuse :migration unless Backup::Restore::Preparation.migrator.call(storage.dirname)

    answer = builder.call(storage.dirname, { **@import, "by" => @by }) || {}
    stop answer["said"] unless answer["import"] == Run::STATUSES[:succeeded]

    judge_database(storage.join(primary))
  end

  # And the import he asked for is in it, with its report: both are there or neither is (Brain2::Import#bring).
  def arrived?(database)
    super && Backup::Source.open(database) do |file|
      file.get_first_value("SELECT COUNT(*) FROM runs WHERE kind = ? AND json_extract(arguments, '$.fingerprint') = ? AND json_extract(arguments, '$.report') IS NOT NULL",
        [ Brain2::Import::KIND, @import["fingerprint"] ]) == 1
    end
  end

  # The packages' folder does not switch.
  def brought = []
  def write_packages(_folder, _names) = nil

  private
    def core = nil

    # Why, in the importer's own words, which name a record by its code or a line by its number, and never what is written there.
    def stop(said) = raise(Backup::Restore::Refused.new(:import, "the import stopped", said: said.presence))
end

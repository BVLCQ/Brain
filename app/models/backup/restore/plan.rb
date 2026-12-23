# What a restore, or the way back from one, would do now, worked out from both Brains and written nowhere: what the gate shows,
# what its ticket binds, and what then starts (ADR-0003, as Opportunity#promotion). Whatever of it changes while the dialog is
# open asks again; nothing else does.
class Backup::Restore::Plan
  # What a Brain has that he would miss, by table: its type in the history, and which rows count. The words are the locale's.
  COUNTED = { "tasks" => "Task", "decisions" => "Decision", "originals" => "Original", "goals" => "Goal", "projects" => "Project", "deliverables" => "Deliverable",
    "people" => "Person", "questions" => "Question", "proposals" => "Proposal", "wins" => "Win", "task_notes" => nil, "conversations" => "Conversation" }.freeze
  ONLY = { "conversations" => "discarded_at IS NULL" }.freeze

  attr_reader :origin

  def self.of(copy: nil, kept: nil)
    new(kept ? Backup::Restore::FromKept.find(kept) : Backup::Restore::FromCopy.find(copy))
  end

  def initialize(origin)
    @origin, @disk = origin, Backup::Trouble.disk_of(Backup::Folder.current)
    @database = back? ? origin.folder.join("storage", Backup::Restore::Preparation.primary) : origin.copy.path.join(Backup::Copy::DATABASE)
    look
  end

  def back? = origin.is_a?(Backup::Restore::FromKept)

  # What the ticket binds: all the lines say, and the last restore, so one that ran takes every ticket before it along.
  def to_h
    { "from" => name, "seal" => seal, "newest" => newest&.name, "gone" => @gone, "changed" => @changed, "stays_closed" => @stays_closed.keys,
      "reconnect" => @reconnect, "after" => Backup::Restore.job.read&.dig("id") }
  end

  def lines
    [ say(back? ? :kept : :copy, name:, at: origin.plan["at"]), newer_copy, gone, changed, stays_closed, stays_set, reconnect,
      say(:keeps), say(:restarts), (keys unless back?) ].compact
  end

  def start(by:)
    back? ? Backup::Restore.back_to(name, by:) : Backup::Restore.from_copy(name, by:)
  end

  private
    # The Brain it would bring, as it lies: quickly, so not proved yet, which the engine does before it touches anything. What
    # cannot be read, or is of a newer version, is refused here already, for the engine's own reason.
    def look
      raise Backup::Restore::Refused, unreadable unless @database.lstat.file?
      raise Backup::Restore::Refused, :newer if origin.newer?

      Backup::Restore::Side.at(@database) { compare Backup::Restore::Side.live, it }
    rescue SQLite3::Exception, SystemCallError
      raise Backup::Restore::Refused, unreadable
    end

    # With his folder's disk pulled out, a copy that does not read says nothing of the copy.
    def unreadable
      return :kept_damaged if back?

      Backup::Trouble.away?(Backup::Folder.current, @disk) ? :folder_missing : :copy_damaged
    end

    # Which one it is: a copy written over since, by its list, is another.
    def seal
      back? ? origin.moment&.utc&.iso8601(6) : Digest::SHA256.file(origin.copy.path.join(Backup::Copy::MANIFEST)).hexdigest
    end

    def name = origin.plan.values_at("copy", "files_from").compact.first

    def compare(live, other)
      since = live.parted_from(other)
      @gone, there, new_here = {}, {}, {}
      tables.each do |table, type|
        here, there[type] = live.records(table, only: ONLY[table]), other.records(table)
        new_here[type] = here.reject { |id, made| there[type][id] == made }
        @gone[table] = new_here[type].size if new_here[type].any?
      end
      types = tables.values.compact
      @changed = live.spoken_of(types, since:).count { |type, id| there[type].key?(id) && !new_here[type].key?(id) }
      @stays_closed = Backup::Restore::Closing.of(other, live.last_words(since:)).to_h { |key, _| [ key, other.agents[key] ] }
      @reconnect = live.open.keys.grep(/\Atoken:/).reject { other.open.key?(it) }.map { live.agents[it] }.uniq.sort
    end

    # The Core's records and those of the extensions that registered a type.
    def tables
      @tables ||= COUNTED.merge(Brain::Extensions.registry.entries(:record_type).to_h { [ Extension::RecordTable.new(it).name, it.attributes[:model] ] })
        .select { |table, _| ApplicationRecord.with_connection { |connection| connection.data_source_exists?(table) } }
    end

    def newest
      @newest ||= Backup::Shelf.new.copies.find { it.moment && !it.ahead? }
    end

    # Said only between two dates: a Brain with none is neither older nor newer.
    def newer_copy
      return if back? || newest.nil? || newest.name == name || origin.moment.nil? || newest.moment <= origin.moment

      say(:newer_copy, at: newest.moment.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M"))
    end

    # The Core's by name, the extensions' together: their words are their own.
    def gone
      return say(:nothing_gone) if @gone.empty?

      core, others = @gone.partition { |table, _| COUNTED.key?(table) }.map(&:to_h)
      parts = core.map { |table, count| say("records.#{table}", count:) }
      parts << say("records.others", count: others.values.sum) if others.any?
      say(:gone, what: parts.to_sentence)
    end

    def changed = (say(:changed, count: @changed) if @changed.positive?)

    def stays_closed
      closed = @stays_closed.except(Backup::Restore::Closing::SETTINGS)
      say(:stays_closed, what: Backup::Restore::Closing.names(closed).to_sentence) if closed.any?
    end

    def stays_set = (say(:stays_set) if @stays_closed.key?(Backup::Restore::Closing::SETTINGS))
    def reconnect = (say(:reconnect, agents: @reconnect.to_sentence) if @reconnect.any?)
    def keys = say(origin.copy.own? ? :keys : :keys_of_another)

    def say(key, **) = I18n.t(key, scope: "restores.gate", **)
end

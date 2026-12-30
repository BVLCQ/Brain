# What a restore, or the way back from one, would do now, worked out from both Brains and written nowhere: what the gate shows,
# what its ticket binds, and what then starts (ADR-0003, as Opportunity#promotion). Whatever of it changes while the dialog is
# open asks again; nothing else does.
class Backup::Restore::Plan
  # Every table is here once (rule A, ADR-0025 item 26; test/static/restore_coverage_test.rb): counted, by its type in the
  # history; said together, under a name of theirs; or left out, for a reason. The words are the locale's.
  COUNTED = %w[ tasks decisions originals goals projects deliverables people questions proposals wins task_notes conversations exports
    extension_records devices ].freeze
  TOGETHER = {
    "profile" => %w[ profiles ], "areas" => %w[ areas ], "routine" => %w[ shifts ], "narratives" => %w[ narratives ], "artifacts" => %w[ artifacts artifact_people ],
    "links" => %w[ doc_links ], "agents" => %w[ harnesses ], "keys" => %w[ credentials ], "egress" => %w[ egress_entries ],
    "details" => %w[ person_aliases involvements deciders evidences task_blocks closures plan_changes progress_declarations duplicate_pairs conversation_turns question_messages ]
  }.freeze
  LEFT_OUT = {
    "openings" => %w[ door_settings extensions sources repositories access_tokens memory_setups approvals ],
    "compared by its columns" => %w[ preferences ], "told by the record it speaks of" => %w[ events ],
    "a file's own row, told by its document" => %w[ active_storage_attachments active_storage_blobs active_storage_variant_records ],
    "Brain's own work, or made again from the records" => %w[ runs run_steps connections_probes doors_attempts memory_documents memory_usages search_records id_sequences ]
  }.freeze
  # A conversation he deleted is not his any more (P-14); a phone that only asked to come in is none yet; memory's keys go with its settings.
  ONLY = { "conversations" => "discarded_at IS NULL", "devices" => "status <> 'pareando'", "credentials" => "key NOT LIKE 'memory.%'" }.freeze
  # The history's types that are no table.
  NO_RECORD = %w[ Backup::Restore Uninstall Update::Apply Health::Fix Setup::Given Setup::ExtensionChoices ].freeze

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

  # What the ticket binds: all the lines say, what is open after, and the last restore, so one that ran takes every ticket
  # before it along.
  def to_h
    { "from" => name, "seal" => seal, "lines" => lines, "openings" => Backup::Restore::Side.mark_of(@openings.rows), "after" => Backup::Restore.job.read&.dig("id") }
  end

  def lines
    @lines ||= [ say(back? ? :kept : :copy, name: Gate::Line.id(name), at: at(origin.moment)), newer_copy, incomplete, *losses, *switches, *packages, say(:keeps), (say(:memory_yes) if Memory::Agreement.current&.stands?), say(:restarts), (keys unless back?) ].compact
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
      @openings = Backup::Restore::Openings.new(other.remember, live, back: back?, brought: origin.brought)
      @gone, @returns, changed, @together = {}, 0, Set.new, Set.new
      said = live.spoken_of(since: live.parted_from(other)).group_by { |type, _| table_of(type) }.transform_values { |of| of.map(&:last) }

      (counted + TOGETHER.values.flatten).each do |table|
        here, there = live.records(table, only: ONLY[table]), other.records(table, only: ONLY[table])
        fresh = here.reject { |id, (made, _)| there[id]&.first == made }.keys
        missing = there.reject { |id, (made, _)| here[id]&.first == made }.keys
        altered = (here.keys - fresh).select { here[it] != there[it] || said[table]&.include?(it) }
        if (group = TOGETHER.find { |_, tables| tables.include?(table) }&.first)
          @together << group if (fresh + missing + altered).any? || said.key?(table)
        else
          @gone[table] = fresh.size if fresh.any?
          @returns += missing.size
          changed.merge(altered.map { [ table, it ] })
          @moved = Original.where(id: fresh, origin: "movido").count if table == "originals"
        end
      end
      @changed = changed.size
      @together << "appearance" if live.preferences != other.preferences
      @together << "sources" if @openings.sources_differ?
      @together << "others" if said.key?(nil)
    end

    # nil for what nothing here knows, which is said all the same.
    def table_of(type)
      return "none" if NO_RECORD.include?(type)

      type.to_s.safe_constantize.try(:table_name).then { it if (counted + TOGETHER.values.flatten + LEFT_OUT.values.flatten).include?(it) }
    end

    # The Core's records and those of the extensions that registered a type, each table once: every package's are in one.
    def counted
      @counted ||= COUNTED | Brain::Extensions.registry.entries(:record_type).map { Extension::RecordTable.new(it).name }
        .select { |table| ApplicationRecord.with_connection { it.data_source_exists?(table) } }
    end

    def newest
      @newest ||= Backup::Shelf.new.copies.find { it.moment && !it.ahead? }
    end

    # Said only between two dates: a Brain with none is neither older nor newer.
    def newer_copy
      return if back? || newest.nil? || newest.name == name || origin.moment.nil? || newest.moment <= origin.moment

      say(:newer_copy, at: at(newest.moment))
    end

    # What the copy itself is without, and altered.
    def incomplete = (say(:incomplete, count: origin.copy.incomplete) if !back? && origin.copy.incomplete.positive?)

    # "Nothing" is said only when no table differs.
    def losses
      return ([ say(:nothing_gone) ] unless incomplete) if @gone.empty? && @returns.zero? && @changed.zero? && @together.empty? && @openings.goes_off.empty? && @openings.reconnect.empty? && @openings.reconnect_some.empty?

      parts = parts_of(@gone)
      [ (say(:gone, what: sentence(parts)) if parts.any?), (say(:moved, count: @moved) if @moved.to_i.positive?), (say(:changed, count: @changed) if @changed.positive?),
        (say(:returns, count: @returns) if @returns.positive?),
        (say(:together, what: @together.sort.map { say("together_names.#{it}") }.then { sentence(it) }) if @together.any?) ]
    end

    # The Core's by name, the extensions' together: their words are their own.
    def parts_of(counts)
      core, others = counts.partition { |table, _| COUNTED.include?(table) }.map(&:to_h)
      parts = core.map { |table, count| say("records.#{table}", count:) }
      parts << say("records.others", count: others.values.sum) if others.any?
      parts
    end

    # An agent whose access of today does not work there is connected again, not turned on.
    def switches
      [ *{ stays_off: @openings.stays_off, goes_off: @openings.goes_off, comes_on: @openings.comes_on, stays_set: @openings.kept }
        .map { |line, names| say(line, what: sentence(Backup::Restore::Openings.lines(names))) if names.any? },
        *{ reconnect: @openings.reconnect, reconnect_some: @openings.reconnect_some }
          .map { |line, agents| say(line, agents: sentence(agents.values.uniq.sort)) if agents.any? },
        (say(:unread_rules, agents: sentence(@openings.unread_rules.sort)) if @openings.unread_rules.any?) ]
    end

    # The packages of the declarative extensions: their folder does not switch, so what comes is what is not there.
    def packages
      return [] if back?
      return [ say(:packages_none) ] if origin.copy.packages.nil?

      left = { packages_left: origin.copy.packages_left }
      return names_of(packages_unreadable: origin.copy.packages, **left) if Backup::Restore::Packages.unreadable?

      comes = origin.brought
      taken, stays = (origin.copy.packages - comes).partition { Backup::Restore::Packages.taken?(it) }
      names_of(packages_come: comes, packages_stay: stays, packages_taken: taken, **left)
    end

    def names_of(lines)
      lines.filter_map { |line, names| say(line, what: sentence(names.map { Gate::Line.theirs(it) })) if names.any? }
    end

    # Memory's keys go with its settings: today's, when he has any.
    def keys
      return say(:keys_today) if @openings.kept_keys?

      say(origin.copy.own? ? :keys : :keys_of_another)
    end

    # The day and the hour of the engine's own moment, or that nobody wrote it down.
    def at(moment)
      local = moment&.in_time_zone(Current.zone) or return Gate::Line.say("restores.undated")

      say(:at, day: local.to_date, time: Gate::Line.id(local.strftime("%H:%M")))
    end

    def sentence(items) = Gate::Line.sentence(items)

    def say(key, **) = Gate::Line.say("restores.gate.#{key}", **)
end

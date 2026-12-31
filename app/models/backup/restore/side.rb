# One of the two Brains of a restore, read and never written: the one that runs (`live`), or one in a file, a copy's or a kept
# one's (`at`), whose schema may be older. It answers its records, what was said of them, and its openings.
#
# **An opening is what makes Brain read, send, run or answer by itself once he said yes.** `openings` is the one table of them
# (rule B, ADR-0025 item 25): each has a key both Brains know it by, whether it is on, and his settings of it. A new switch goes
# in here, or test/static/restore_coverage_test.rb fails.
class Backup::Restore::Side
  ON = [ 1, true ].freeze
  # The tables whose rows never change, and so have no `updated_at`.
  WRITTEN_ONCE = %w[ evidences egress_entries ].freeze

  class << self
    def live = new { |sql| ApplicationRecord.with_connection { it.select_all(sql).to_a } }

    # An older schema has no such table or column yet: nothing of it is there.
    def at(database)
      Backup::Source.open(database) do |file|
        yield(new do |sql|
          file.prepare(sql) { it.execute.each_hash.to_a }
        rescue SQLite3::SQLException => error
          error.message.start_with?("no such") ? [] : raise
        end)
      end
    end

    # What tells a value from another, and says nothing of it: a token, a folder, a key. The same whether a row was read here (`rows`)
    # or by its model, which gives bytes that are no text as they are.
    def mark_of(value) = Digest::SHA256.hexdigest("restore/#{value.is_a?(Hash) ? JSON.generate(Approval.canonical(value)) : value.to_s.dup.force_encoding(Encoding::UTF_8).scrub}").first(16)

    # The marks a restore may have left of an opening that is as it is now: before `target` was kept, a source with none had no word of it.
    def marks_of(row) = [ mark_of(row), (mark_of(row.except("target")) if row.is_a?(Hash) && row.key?("target") && row["target"].nil?) ].compact
  end

  def initialize(&query)
    @query = query
  end

  # The records of a table: when each was made and last written, by id. After two Brains part, the same id is another record.
  def records(table, only: nil)
    rows("SELECT id, created_at, #{WRITTEN_ONCE.include?(table) ? "created_at" : "updated_at"} AS written FROM #{table}#{" WHERE #{only}" if only}")
      .to_h { [ it["id"], it.values_at("created_at", "written") ] }
  end

  # The theme, the keys and whatever else is on the preferences' row that is no opening.
  def preferences
    @preferences ||= rows("SELECT * FROM preferences ORDER BY id LIMIT 1").first.to_h.then do |row|
      { "theme" => row["theme"] || "auto", "number_keys" => bag(row["number_keys"]), "export_defaults" => bag(row["export_defaults"]).except(Backup::Settings::KEY, Preference::AgentLimits::KEY) }
    end
  end

  # The last event both have. A history is only added to (ADR-0001), so two of them are the same up to where they part.
  def parted_from(other)
    low, high = 0, [ last_event, other.last_event ].min
    while low < high
      middle = (low + high + 1) / 2
      event_up_to(middle) == other.event_up_to(middle) ? low = middle : high = middle - 1
    end
    low
  end

  # What something was said of after this event: [ type, id ].
  def spoken_of(since:)
    rows("SELECT DISTINCT eventable_type, eventable_id FROM events WHERE id > ?", since).map(&:values)
  end

  # In the order they are written: the folder of the copies before the consent to it.
  def openings
    @openings ||= { **settings, **doors, **extensions, **networks, **sources, **repositories, **agents, **devices, **rules, **approvals }
  end

  # The name of each one whose key does not say it.
  def names
    @names ||= token_rows.to_h { [ agent_key(it), it["agent"].presence || it["name"] ] }
      .merge(repository_rows.to_h { [ "repository:#{self.class.mark_of(it["path"])}", File.basename(it["path"]) ] }, device_rows.to_h { [ device_key(it), it["name"] ] }, rule_rows.to_h { |key, _, agent| [ key, agent ] })
  end

  # Memory's keys as they are stored, encrypted: they go with its settings, so no key ever meets another provider.
  def memory_keys = @memory_keys ||= rows("SELECT key, value FROM credentials WHERE key LIKE 'memory.%'").to_h(&:values)

  # The extensions' own, stored the same way: each goes with his yes to that extension's hosts.
  def extension_keys = @extension_keys ||= rows("SELECT key, value FROM credentials WHERE key LIKE 'extension.%'").to_h(&:values)

  # What the last restore that went live here wrote (Closing), or nil.
  def last_closing
    (@last_closing ||= bag(rows("SELECT particulars FROM events WHERE action = ? ORDER BY id DESC LIMIT 1", Backup::Restore::Closing::ACTION).first.to_h["particulars"])).presence
  end

  # Whether he ever set the folder or the hours of the copies: with none, what `openings` has of them is what a new Brain has.
  def chose_backup?
    @chose_backup ||= [ bag(rows("SELECT export_defaults FROM preferences ORDER BY id LIMIT 1").first.to_h["export_defaults"]).key?(Backup::Settings::KEY) ]
    @chose_backup.sole
  end

  # Read whole while its file is open.
  def remember = tap { [ openings, names, memory_keys, extension_keys, last_closing, chose_backup? ] }

  protected
    def last_event = @last_event ||= rows("SELECT COALESCE(MAX(id), 0) AS id FROM events").first.to_h["id"].to_i

    def event_up_to(id) = rows("SELECT id, action, created_at FROM events WHERE id <= ? ORDER BY id DESC LIMIT 1", id)

  private
    # What is written there may be anything: a text of bytes that are none is read with them marked, and a bag that is not one is empty.
    def rows(sql, *values)
      @query.call(values.any? ? ApplicationRecord.sanitize_sql([ sql, *values ]) : sql).map { |row| row.transform_values { it.is_a?(String) ? it.dup.force_encoding(Encoding::UTF_8).scrub : it } }
    end

    def bag(text, kind = Hash)
      JSON.parse(text.to_s).then { it.is_a?(kind) ? it : kind.new }
    rescue JSON::ParserError
      kind.new
    end

    def switch(row, on = row["enabled"], **settings) = { "on" => ON.include?(on), **settings.stringify_keys }

    # Those of one row: the copies' folder and hours, what an agent may bring in his name, memory with its providers and mental models,
    # Auto-sync, developer mode. One he never set is not there.
    def settings
      row = rows("SELECT * FROM preferences ORDER BY id LIMIT 1").first.to_h
      auto_sync = AutoSync::Settings.new(bag(row["auto_sync"])).state
      kept = bag(row["export_defaults"])
      { "backup_settings" => { "on" => true, **Backup::Settings.new(kept[Backup::Settings::KEY]).state },
        "agent_limits" => { "on" => true, "choices" => Preference::AgentLimits.read(kept) }, "memory_setup" => memory_setup,
        "auto_sync" => ({ "on" => auto_sync.delete("enabled"), **auto_sync } if bag(row["auto_sync"]).present?),
        "developer_mode" => switch(row, row["developer_mode"]) }.compact
    end

    # With a provider on, or a key pasted, and nothing chosen, it is the default he has.
    def memory_setup
      row = rows("SELECT * FROM memory_setups ORDER BY id LIMIT 1").first
      return unless row || memory_keys.any? || Brain::Extensions.registry.memory_providers.any? { extensions.dig("extension:#{it.extension}", "on") }

      saved = row.to_h.slice(*MemorySetup::KEPT).transform_values { it.is_a?(String) && it.start_with?("{") ? bag(it) : it }
      { "on" => true, **MemorySetup.new("mode" => MemorySetup.starting_mode, **saved).attributes.slice(*MemorySetup::KEPT), "keys" => memory_keys.transform_values { self.class.mark_of(it) } }
    end

    # One that is no more opens nothing, on or off, so it is no opening.
    def doors
      rows("SELECT * FROM door_settings").reject { DoorSetting.retired?(it["door"]) }.to_h { [ "door:#{it["door"]}", switch(it, consent: it["declaration_fingerprint"]) ] }
    end

    def extensions = @extensions ||= rows("SELECT * FROM extensions").to_h { [ "extension:#{it["name"]}", switch(it) ] }

    # His yes to an extension's own hosts, by its last word (Extension::Network), with the marks of its keys.
    def networks
      rows("SELECT extensions.name, events.action, events.particulars FROM extensions JOIN events ON events.id =
        (SELECT MAX(said.id) FROM events AS said WHERE said.eventable_type = 'Extension' AND said.eventable_id = extensions.id AND said.action IN (?))", Extension::Network::SAID).to_h do |row|
        keys = extension_keys.select { |key, _| key.start_with?("extension.#{row["name"]}.") }
        [ "network:#{row["name"]}", { "on" => row["action"] == Extension::Network::YES, "declaration" => bag(row["particulars"])["declaration"], "keys" => keys.transform_values { self.class.mark_of(it) } } ]
      end
    end

    def sources
      rows("SELECT * FROM sources").to_h { [ "source:#{it["kind"]}/#{it["key"]}", switch(it, target: it["target"], window: it["window"], read_tools: bag(it["read_tools"], Array)) ] }
    end

    def repositories = repository_rows.to_h { [ "repository:#{self.class.mark_of(it["path"])}", { "on" => true } ] }

    # Each agent with its tokens that work; an Auto-sync run's own ends with its run. A terminal's has no agent but its name.
    def agents
      token_rows.group_by { agent_key(it) }.transform_values do |rows|
        working = rows.select { it["revoked_at"].nil? && (it["expires_at"].nil? || it["expires_at"] > now) }
        { "on" => working.any?, "tokens" => working.map { self.class.mark_of(it["token_digest"]) }.sort }
      end
    end

    def agent_key(row) = "agent:#{row["slug"] || "/#{row["name"]}"}"

    # Each phone by its session, on while that gets in: until he takes it away, or it ends unused.
    def devices = device_rows.to_h { [ device_key(it), { "on" => it["status"] == "autorizado" && it["session_ends_at"].to_s > now } ] }

    def device_key(row) = "device:#{self.class.mark_of(row["session_digest"])}"

    # As the database writes a moment, down to the second.
    def now = @now ||= Time.current.utc.strftime("%Y-%m-%d %H:%M:%S")

    # What he let an agent do for good ("liberar sempre", Question::Answerable).
    def rules = rule_rows.to_h { |key,| [ key, { "on" => true } ] }

    # His yes to one exact payload of a door: it opens nothing by itself, and one he withdrew, or that a send already spent
    # (Approval.spent), must not count again.
    def approvals
      spent = rows(Approval.spent.where(approvable_type: "DoorSetting").select(:id).to_sql).pluck("id")
      rows("SELECT id, created_at, withdrawn_at FROM approvals WHERE approvable_type = 'DoorSetting'")
        .to_h { [ "approval:#{it["created_at"]}", switch(it, it["withdrawn_at"].nil? && spent.exclude?(it["id"])) ] }
    end

    def repository_rows = @repository_rows ||= rows("SELECT path FROM repositories")

    # A pairing that waits is no phone yet.
    def device_rows
      @device_rows ||= rows("SELECT name, status, session_digest, session_ends_at FROM devices WHERE status <> 'pareando' AND session_digest IS NOT NULL")
    end

    def token_rows
      @token_rows ||= rows("SELECT access_tokens.*, harnesses.name AS agent, harnesses.slug FROM access_tokens LEFT JOIN harnesses ON harnesses.id = access_tokens.harness_id WHERE presence = 'agent'")
    end

    # [ key, rule, agent ] of each one an answer of his grants, by the last time he gave it: an answer may come back without its
    # permission. One withdrawn since (#138) is granted no more, and one that every answer found there already (`rule_held`) is no
    # answer's: he wrote it in the file himself, and no restore touches it.
    def rule_rows
      @rule_rows ||= rows(<<~SQL, Question::ALLOW_ALWAYS).map { |row| [ "rule:#{row["slug"]}/#{row["rule"]}", row["rule"], row["agent"] ] }
        SELECT harnesses.slug, harnesses.name AS agent, json_extract(events.particulars, '$.rule') AS rule
        FROM events JOIN questions ON questions.id = events.eventable_id JOIN runs ON questions.run = 'run-' || runs.id
          JOIN harnesses ON harnesses.id = json_extract(runs.arguments, '$.harness')
        WHERE events.eventable_type = 'Question' AND events.action = 'question_answered' AND json_extract(events.particulars, '$.rule') IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM events AS withdrawal, json_each(withdrawal.particulars, '$.rules') AS taken
            WHERE withdrawal.action = 'harness_rules_withdrawn' AND withdrawal.eventable_type = 'Harness' AND withdrawal.eventable_id = harnesses.id
              AND withdrawal.id > events.id AND taken.value = json_extract(events.particulars, '$.rule'))
        GROUP BY harnesses.id, json_extract(events.particulars, '$.rule')
        HAVING MAX(questions.answer IS ? AND events.id = (SELECT MAX(answered.id) FROM events AS answered
            WHERE answered.eventable_type = 'Question' AND answered.eventable_id = questions.id AND answered.action = 'question_answered'))
          AND MAX(json_extract(events.particulars, '$.rule_held') IS NULL)
      SQL
    end
end

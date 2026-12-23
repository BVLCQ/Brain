# One of the two Brains of a restore, read and never written: the one that runs (`live`), or one in a file, a copy's or a kept
# one's (`at`), whose schema may be older. It answers what it has, what it has open, and what was said last of each opening.
#
# An opening is what works, or leaves this computer, by itself once he said yes: a door, Auto-sync, a source it reads, an
# extension, memory, developer mode, an agent's token, a door's approval. Each has a key both Brains know it by, and how far it
# opens (`how`: a door's consent, a token's scopes, the hosts memory sends to), so a narrower one is not the same one.
class Backup::Restore::Side
  # The events that say something of an opening, and the key of the opening each speaks of.
  SOURCE = ->(said) { "source:#{(said["source"].is_a?(Hash) ? said["source"] : said).values_at("kind", "key").join("/")}" }
  SPEAKS = {
    "door_setting_enabled" => ->(said) { "door:#{said["door"]}" }, "door_setting_disabled" => ->(said) { "door:#{said["door"]}" },
    "preference_backup_changed" => ->(_) { Backup::Restore::Closing::SETTINGS },
    "preference_auto_sync_changed" => ->(_) { "auto_sync" },
    "preference_developer_mode_enabled" => ->(_) { "developer_mode" }, "preference_developer_mode_disabled" => ->(_) { "developer_mode" },
    **Extension::SWITCHES.index_with { ->(said) { "extension:#{said["extension"]}" } },
    "memory_setup_changed" => ->(_) { "memory" },
    **%w[ source_added source_listed source_revised source_removed ].index_with { SOURCE }
  }.freeze
  # Those that speak of a row, by its id.
  OF_ROWS = %w[ access_token_revoked approval_withdrawn ].freeze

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

    # What tells a token from another, which says nothing of the token.
    def mark_of(digest) = Digest::SHA256.hexdigest("restore/#{digest}").first(16)
  end

  def initialize(&query)
    @query = query
  end

  # The records of a table, each by its id and when it was made: after two Brains part, the same id is another record.
  def records(table, only: nil)
    rows("SELECT id, created_at FROM #{table}#{" WHERE #{only}" if only}").to_h { [ it["id"], it["created_at"] ] }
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

  # The records of these types something was said of after this event: [ type, id ].
  def spoken_of(types, since:)
    rows("SELECT DISTINCT eventable_type, eventable_id FROM events WHERE id > ? AND eventable_type IN (?)", since, types).map(&:values)
  end

  # What is open now: how far, by key.
  def open
    @open ||= { **doors, **switches, **extensions, **memory, **sources, **tokens, **approvals }
  end

  # What was said last, after this event, of each opening: how far it stands open now, nil for one that is closed. One that only
  # the Brain before this one spoke of comes with what that one said (Closing), unless it was spoken of here since.
  def last_words(since:)
    rows("SELECT action, eventable_id, particulars FROM events WHERE id > ? AND action IN (?) ORDER BY id", since, [ *SPEAKS.keys, *OF_ROWS, Backup::Restore::Closing::ACTION ])
      .each_with_object({}) do |event, words|
        said = bag(event["particulars"])
        if event["action"] == Backup::Restore::Closing::ACTION
          words.merge!(said["words"].to_h)
        elsif (key = OF_ROWS.include?(event["action"]) ? closed_rows[[ event["action"], event["eventable_id"] ]] : SPEAKS.fetch(event["action"]).call(said))
          words[key] = open[key]
        end
      end
  end

  # Whose token it is: the agent's name.
  def agents = @agents ||= token_rows.to_h { [ "token:#{self.class.mark_of(it["token_digest"])}", it["agent"].presence || it["name"] ] }

  protected
    def last_event = @last_event ||= rows("SELECT COALESCE(MAX(id), 0) AS id FROM events").first.to_h["id"].to_i

    def event_up_to(id) = rows("SELECT id, action, created_at FROM events WHERE id <= ? ORDER BY id DESC LIMIT 1", id)

  private
    def rows(sql, *values) = @query.call(ApplicationRecord.sanitize_sql([ sql, *values ]))

    def bag(text)
      JSON.parse(text.to_s)
    rescue JSON::ParserError
      {}
    end

    def on(table) = rows("SELECT * FROM #{table} WHERE enabled")

    def doors = on("door_settings").to_h { [ "door:#{it["door"]}", [ it["declaration_fingerprint"] ].compact ] }

    def switches
      preference = rows("SELECT * FROM preferences ORDER BY id LIMIT 1").first.to_h
      auto_sync = AutoSync::Settings.new(bag(preference["auto_sync"]))
      { "auto_sync" => ([ *auto_sync.times, ("catch_up" if auto_sync.catch_up?) ].compact if auto_sync.enabled?),
        "developer_mode" => ([] if preference["developer_mode"] == 1),
        Backup::Restore::Closing::SETTINGS => [ JSON.generate(Backup::Settings.new(bag(preference["export_defaults"])[Backup::Settings::KEY]).state) ] }.compact
    end

    def extensions = on("extensions").to_h { [ "extension:#{it["name"]}", [] ] }

    # Memory is on with a provider's extension on, in any mode but `none`; how far it opens is what runs for it, which the watch
    # over the services starts by itself (Services::Watch), and where it sends.
    def memory
      return {} unless Brain::Extensions.registry.memory_providers.any? { extensions.key?("extension:#{it.extension}") }

      saved = rows("SELECT * FROM memory_setups ORDER BY id LIMIT 1").first.to_h.slice(*MemorySetup::Configurable::CHOSEN)
      setup = MemorySetup.new(saved.to_h { |name, value| [ name, value.is_a?(String) && value.start_with?("{") ? bag(value) : value ] })
      setup.mode == "none" ? {} : { "memory" => MemorySetup::SLOTS.select { setup.runs?(it) }.map { "#{it}=#{setup.provider_of(it)}" } + setup.egress.flat_map(&:hosts).uniq }
    end

    def sources = on("sources").to_h { [ "source:#{it["kind"]}/#{it["key"]}", Array(bag(it["read_tools"])) ] }

    # An Auto-sync run's own token ends with its run.
    def tokens
      now = Time.current.utc.strftime("%Y-%m-%d %H:%M:%S")
      token_rows.select { it["revoked_at"].nil? && it["presence"] == "agent" && (it["expires_at"].nil? || it["expires_at"] > now) }
        .to_h { [ "token:#{self.class.mark_of(it["token_digest"])}", Array(bag(it["scopes"])) ] }
    end

    def token_rows
      @token_rows ||= rows("SELECT access_tokens.*, harnesses.name AS agent FROM access_tokens LEFT JOIN harnesses ON harnesses.id = access_tokens.harness_id")
    end

    def approval_rows = @approval_rows ||= rows("SELECT id, created_at, withdrawn_at FROM approvals WHERE approvable_type = 'DoorSetting'")

    def approvals = approval_rows.select { it["withdrawn_at"].nil? }.to_h { [ "approval:#{it["created_at"]}", [] ] }

    def closed_rows
      @closed_rows ||= token_rows.to_h { [ [ "access_token_revoked", it["id"] ], "token:#{self.class.mark_of(it["token_digest"])}" ] }
        .merge(approval_rows.to_h { [ [ "approval_withdrawn", it["id"] ], "approval:#{it["created_at"]}" ] })
    end
end

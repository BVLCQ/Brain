# Who is acting, and when, for the request or job at hand. Authentication sets the presence (D-10, F-04): it comes
# from the session or the token, never from input or an environment variable. Rails resets Current between requests
# and jobs, so the machine's zone is read again for each one (B-14).
class Current < ActiveSupport::CurrentAttributes
  PRESENCES = %w[ owner agent unattended system ].freeze
  ACTOR_KINDS = %w[ owner agent autosync system import extension ].freeze

  ACTOR_KIND_OF_PRESENCE = { "owner" => "owner", "agent" => "agent", "unattended" => "autosync", "system" => "system" }.freeze

  # `undoing` is the event Event#undo is undoing: each event its inverse records points back at it (ADR-0001 §5).
  # `command` is the extension command running now (Brain::Extensions.run): an extension writes only inside one (R5).
  # `recorded_event_ids` are the events recorded so far (Event, after_create), which the toast's Desfazer undoes together.
  # `scopes` are the verified token's, for a request an agent makes (F-03): the command layer reads them, nothing else.
  # `caller_voice` is who called the served extension command running now ({ voice:, quote: }), and `lent_voice` is that voice
  # lent to the command's own records alone (Brain::Extensions.speaking_for, P3-02).
  # `via` is how the request came in (`ui`, `cli` or `mcp`, D-06): the owner's session, a token on the JSON face, or a
  # token on the JSON face that /mcp dispatched; the transport says it, never a header.
  attribute :presence, :actor_kind, :actor_name, :run, :quote, :zone, :undoing, :command, :scopes, :caller_voice, :lent_voice, :via,
    :recorded_event_ids

  # The events this request or job recorded, in order, so the owner's page can offer to take them back (E-11).
  def recorded_event_ids
    super || self.recorded_event_ids = []
  end

  def actor_kind
    super || ACTOR_KIND_OF_PRESENCE[presence]
  end

  # Sets the attributes for the block, then puts back exactly what was stored before it. Rails' `set` reads each old
  # value through its reader after assigning the ones before it, so `actor_kind`, which falls back to the presence, came
  # back as the new presence's: after `set(presence: "system", actor_kind: nil) { … }`, the owner's next event said
  # `system` (P3-06).
  def set(changes)
    stored = changes.keys.index_with { attributes[it] }
    changes.each { |key, value| public_send(:"#{key}=", value) }
    yield
  ensure
    stored&.each { |key, value| public_send(:"#{key}=", value) }
  end

  # The extension acting now, with its own scoped identity (P1-17, spec/11 §5.4), or nil when none is.
  def acting_extension
    actor_name if actor_kind == "extension"
  end

  # An agent passing on the owner's own words, which it quotes (D-06, D-07). An extension never relays the owner.
  def relaying?
    presence == "agent" && quote.present? && acting_extension.nil?
  end

  # Who speaks, as the autonomy policy reads it (ADR-0003): the presence, with an agent relaying the owner apart. An
  # extension speaks for itself under whatever presence drove it, never with the owner's or the system's voice (R7);
  # while nobody is present it is the unattended run it belongs to (D-10).
  def voice
    if lent_voice
      lent_voice
    elsif acting_extension && presence.in?(%w[ owner agent system ])
      "extension"
    elsif relaying?
      "relay"
    else
      presence
    end
  end

  # The owner speaks: in person, or through an agent relaying him.
  def owner_voice?
    voice.in?(%w[ owner relay ])
  end

  # An agent, an unattended run or an extension speaks for itself.
  def agent_voice?
    voice.in?(%w[ agent unattended extension ])
  end

  def zone
    super || self.zone = machine_zone
  end

  def time
    Time.current.in_time_zone(zone)
  end

  def today
    time.to_date
  end

  private
    def machine_zone
      ActiveSupport::TimeZone[zone_name_from_env] || ActiveSupport::TimeZone[zone_name_from_localtime] ||
        ActiveSupport::TimeZone[Time.now.utc_offset] || ActiveSupport::TimeZone["UTC"]
    end

    def zone_name_from_env
      ENV["TZ"].to_s.delete_prefix(":")
    end

    def zone_name_from_localtime
      File.readlink("/etc/localtime")[%r{zoneinfo/(.+)\z}, 1].to_s
    rescue SystemCallError
      ""
    end
end

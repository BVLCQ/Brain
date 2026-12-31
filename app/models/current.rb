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
  # `via` is how the request came in (`ui`, `cli`, `mcp` or `phone`, D-06): the owner's session, a token on the JSON face, a
  # token on the JSON face that /mcp dispatched, or a device of his at the phone's door; the transport says it, never a header.
  # `device` is the phone the request came from, which its events keep, and `for_a_phone` is true while a command that says a phone may
  # run it is running: the command layer alone says so (Commandable#authorize_command), and Autonomy::Policy asks.
  # `letting_in` is the phone he pressed "É este" for (Configurations::PhoneAuthorizationsController), while that press runs, and
  # `opening_program` the extension whose "Abrir o …" he pressed (Configurations::PhoneProgramsController).
  # `limit` is the switch that the command running now answers to (Autonomy::Limits), `unheard` the owner's words that an agent relayed while
  # it was off, which speak for nobody, and `refused_yeses` the ones refused so far, which the command layer keeps for his page.
  attribute :limit, :unheard, :refused_yeses
  attribute :presence, :actor_kind, :actor_name, :run, :quote, :zone, :undoing, :command, :scopes, :caller_voice, :lent_voice, :via,
    :recorded_event_ids, :device, :for_a_phone, :letting_in, :opening_program

  # The events this request or job recorded, in order, so the owner's page can offer to take them back (E-11).
  def recorded_event_ids
    super || self.recorded_event_ids = []
  end

  def refused_yeses
    super || self.refused_yeses = []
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
  # while nobody is present it is the unattended run it belongs to (D-10). The owner at his phone is not there in person
  # (ADR-0035 item 9), so what asks for `owner` refuses it.
  def voice
    if lent_voice
      lent_voice
    elsif acting_extension && presence.in?(%w[ owner agent system ])
      "extension"
    elsif relaying?
      "relay"
    elsif presence == "owner" && via == "phone"
      "phone"
    else
      presence
    end
  end

  # The owner speaks: in person, from his phone, or through an agent relaying him. It says whose word it is (D-11), never that he is at
  # the computer: what only he does there asks for the voice `owner`.
  def owner_voice?
    voice.in?(%w[ owner relay phone ])
  end

  # The owner himself, on a page of Brain's, at the computer or at his phone: he presses a control, and nobody speaks for him.
  def owner_himself?
    voice.in?(%w[ owner phone ])
  end

  # The request came through the phone's door, whoever speaks in it now: the owner, or an extension his press is running.
  def from_a_phone?
    presence == "owner" && via == "phone"
  end

  # An agent, an unattended run or an extension speaks for itself.
  def agent_voice?
    voice.in?(%w[ agent unattended extension ])
  end

  def zone
    super || self.zone = Brain::MachineZone.zone
  end

  def time
    Time.current.in_time_zone(zone)
  end

  def today
    time.to_date
  end
end

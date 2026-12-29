# The owner's yes to a command that asks for it (spec/04 §5, D-04, D-06, ADR-0003): the gate a command declares, and the
# one-time ticket its dialog carries.
#
# The dialog shows what the command will do and carries a ticket, signed and good for TICKET_TTL, that names the command
# and the digest of exactly what will run (its payload and its destination) with a nonce. On submit the digest is worked
# out again from what would run now and compared: a payload or a destination that changed since (the owner edited, the
# agent remade the draft) refuses the ticket, and the dialog comes back with the new one, so editing cancels the
# approval. The approval keeps the nonce under a unique index, so a ticket approves once, even when two submits race.
#
# Who answers, and how (`admit`):
# - the owner in his session: the ticket, and the gate's own answer (a reason; the typed "ok");
# - the owner at his phone: the same, for a `confirm` gate alone (Brain::Commands::Declaration#phone?), and no approval is kept of it;
# - an agent relaying him (D-06): his literal "ok" or "aprovo" as the quote ("ok" alone for typed consent), and the reason;
# - anyone else never approves, so no approval is taken for them: the gate asks them only for a reason gate's reason, and
#   who may act at all is the command's class (Autonomy::Policy at the layer, the model's own checks), as ADR-0003 has it.
#   An owner act or a door of an agent alone is `gate_required` there, of nobody present `forbidden_presence` (D-10); an
#   agent's own fact run it may still cancel (P3-06).
class Gate
  KINDS = %w[ confirm exact_payload structural reason typed_consent ].freeze
  # The gates whose answer is a reason: the command declares a `reason` param, and the gate requires it.
  REASONED = %w[ structural reason ].freeze
  # What the owner types for typed consent. His own field loses the ASCII spaces at either end, as the owner's pick D does
  # (`.trim() !== "ok"`), and is compared exactly: never folded (`OK` is refused), and no other space is trimmed (a
  # no-break space, a tab, U+0085).
  TYPED_CONSENT = "ok"
  TICKET_TTL = 30.minutes
  # A ticket is a few hundred characters; anything longer is no ticket, and is not even read.
  TICKET_MAX = 1_000
  # The digest the dialog shows: its first characters. The ticket binds the whole of it.
  SHORT_DIGEST = 8

  attr_reader :declaration, :payload, :destination

  def self.verifier
    Rails.application.message_verifier("gate_tickets")
  end

  # The owner's typed word, as TYPED_CONSENT says it is read.
  def self.typed_consent?(typed)
    typed.is_a?(String) && typed.gsub(/\A +| +\z/, "") == TYPED_CONSENT
  end

  def initialize(declaration, payload:, destination:)
    @declaration, @payload, @destination = declaration, payload, destination
  end

  def kind = declaration.gate
  def name = declaration.name

  def reasoned? = REASONED.include?(kind)

  # What the approval binds: the command, where it acts and exactly what it carries.
  def bound
    { command: name, destination:, payload: }
  end

  def digest
    Approval.digest(bound)
  end

  def short_digest
    digest.first(SHORT_DIGEST)
  end

  # A fresh ticket for the dialog: one approval of what would run now.
  def ticket
    self.class.verifier.generate({ "command" => name, "digest" => digest, "nonce" => SecureRandom.uuid }, purpose: :gate, expires_in: TICKET_TTL)
  end

  # Whether a ticket of this command, still good, was for something else: what it approved changed since.
  def changed?(ticket)
    data = read(ticket)
    data.present? && data["command"] == name && !matches?(data)
  end

  # Lets the call through for whoever speaks now (Current), or raises the refusal. Answers the ticket's nonce for the
  # owner's own page, nil for anyone else.
  def admit(ticket: nil, reason: nil, typed: nil)
    case Current.voice
    when "owner", "phone" then admit_owner(ticket, reason, typed)
    when "relay" then admit_relay(reason)
    else admit_alone(reason)
    end
  end

  private
    def admit_owner(ticket, reason, typed)
      refuse :required if ticket.nil?
      data = read(ticket)

      refuse :ticket if data.nil? || data["command"] != name
      refuse :payload_changed unless matches?(data)
      require_reason reason
      refuse :typed, field: "typed" if kind == "typed_consent" && !self.class.typed_consent?(typed)

      data["nonce"]
    end

    def matches?(data)
      ActiveSupport::SecurityUtils.secure_compare(data["digest"].to_s, digest)
    end

    def admit_relay(reason)
      if kind == "typed_consent"
        refuse :typed_relayed unless Current.quote.to_s.squish.downcase == TYPED_CONSENT
      else
        Approval.refuse_unless_literal(action: name)
      end
      require_reason reason

      nil
    end

    def admit_alone(reason)
      require_reason reason

      nil
    end

    def read(ticket)
      if ticket.is_a?(String) && ticket.length <= TICKET_MAX
        data = self.class.verifier.verified(ticket, purpose: :gate)
        data if data.is_a?(Hash)
      end
    rescue ActiveSupport::MessageVerifier::InvalidSignature, ArgumentError
      nil
    end

    def require_reason(reason)
      refuse :reason, field: "reason" if reasoned? && !(reason.is_a?(String) && reason.present?)
    end

    def refuse(key, **details)
      raise Brain::Error::GateRequired.new(I18n.t(key, scope: "gates.refusals", action: name), **details)
    end
end

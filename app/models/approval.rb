# The owner's yes (D-06, L-01; ADR-0003): to a proposal, a plan change or a door's exact payload. It comes from the
# owner's browser session (`via: ui`, where confirming the form is the approval), or from the CLI or an agent over MCP
# relaying what the owner said, with his words as the quote (`via: cli | mcp`). An agent alone, an unattended
# Auto-sync run and the system's own steps never approve (D-10).
#
# A door's approval is bound to the digest of the exact payload the owner saw (Brain 2's focus plan sha, share content
# hash and feedback text sha): a payload that changed afterwards needs a new approval. Approvals go one item at a
# time; there is no batch for doors (D-08).
#
# A command's gate (P3-04, Gate) approves the act's event, names the command and binds what ran; the owner's dialog
# gives it the nonce of its one-time ticket, which the unique index lets approve once.
#
# One yes is one act or one send ("Each door run is still approved item by item on its exact payload", O-07), so an
# approval ends in one of two ways: the owner withdraws it, or it is spent. `active` is the one answer to whether a run may
# still start under it: the runner (`verify`), the undo that withdraws it and Atividade (Event::Undoable) all read it there.
class Approval < ApplicationRecord
  include Eventable, Refusable

  VIAS = %w[ ui cli mcp ].freeze
  # Where each voice comes in: the owner through his session, an agent relaying him through the CLI or MCP. No yes comes from a phone.
  VIAS_OF_VOICE = { "owner" => %w[ ui ], "relay" => %w[ cli mcp ], "phone" => [] }.freeze
  # The owner's literal answer an agent relays (gates.ACCEPTED_WORDS). The surfaces' words (`tui`, `painel`) are not
  # among them: the UI's attestation is the owner's own session, so a relayed `painel` is a forgery.
  WORDS = %w[ ok aprovo ].freeze
  # The commands whose yes stays, of the closed list the rulings name.
  STANDING = Brain::Extensions::Manifest::STANDING_APPROVALS.flat_map { |(extension, _door), actions| actions.keys.map { "#{extension}.#{it}" } }.freeze
  # A refused answer is echoed only up to this length, so a pasted secret never lands in a message.
  ECHO_LIMIT = 40

  acts :granted, as: :owner_act, undo: ->(_event, **provenance) { withdraw(**provenance) }
  acts :withdrawn, as: :owner_act, irreversible: "a withdrawn approval stays withdrawn: the owner approves again"

  belongs_to :approvable, polymorphic: true

  # It lets nothing more happen: an act's event used it as it was given, and a door's went with the run that ended well. A
  # run that failed, never answered or only looked spends nothing: until one ends well, another may start under the same yes (spec/06 §2). A send to his calendar
  # that ended spends it whatever it wrote, for what was left had begun, or was there; so does one of a folder, of a one-pager, or of a copy.
  #
  # One that stays is spent by none of its runs (`standing`, J-05): he takes it back, or something it rests on changes (Doors::Folder::StandingYes).
  scope :spent, -> { where.not(id: standing.select(:id)).merge(where(approvable_type: "Event").or(where(id: Doors::Attempt.sent.select(:approval_id))).or(where(id: Doors::Calendar::Sending.ended_approvals)).or(where(id: Doors::Folder::Sending.ended_approvals)).or(where(id: Doors::OnePager::Sending.ended_approvals)).or(where(id: Doors::Copy::Sending.ended_approvals))) }
  scope :standing, -> { where(approvable_type: "DoorSetting", command: STANDING) }
  scope :active, -> { where(withdrawn_at: nil).where.not(id: spent.select(:id)) }

  attr_readonly :approvable_type, :approvable_id, :presence, :via, :quote, :payload_digest, :command, :nonce

  validates :presence, inclusion: { in: Current::PRESENCES }
  validates :via, inclusion: { in: VIAS }

  class << self
    # `payload` is what the owner saw, for a door: its exact content (a String, digested as it is) or its structure
    # (digested as canonical JSON). A gate with nothing to bind gives none.
    # `via` is how the owner's yes came in, which the request's transport says (Current.via, set by authentication).
    # `command` and `nonce` are a gate's: the command approved and the owner's one-time ticket (Gate).
    def grant(approvable, via: Current.via, payload: nil, command: nil, nonce: nil, prov: nil, source: nil)
      Autonomy::Policy.authorize("approval", action: "approval_granted")
      refuse_via(via.to_s)
      refuse_unless_literal if Current.relaying?

      transaction do
        approval = create!(approvable:, presence: Current.presence, via:, quote: Current.quote, payload_digest: digest(payload), command:, nonce:)
        approval.track_event :granted, prov:, source:, particulars: approval.state
        approval
      end
    rescue ActiveRecord::RecordNotUnique
      # Only the nonce is unique: a gate's ticket that another submit has just used (P3-04). The caller's transaction,
      # which holds the act, rolls back with this refusal.
      raise Brain::Error::GateRequired, I18n.t("gates.refusals.used", action: command || "approval_granted")
    end

    # The approval in force for this exact payload, or `gate_required`: an approval of another payload does not count, nor
    # one that is spent. With `only`, that very one: a run started by one yes never goes out under another that says the same.
    def verify(approvable, payload: nil, only: nil)
      given = where(approvable:)
      given = given.where(id: only.id) if only
      same = given.where(payload_digest: digest(payload))

      same.active.order(:id).last || raise(Brain::Error::GateRequired,
        I18n.t(only&.reload&.withdrawn? ? :withdrawn : why_none(given, same), scope: "approvals.refusals", approvable: label_of(approvable)))
    end

    def digest(payload)
      case payload
      when nil then nil
      when String then Digest::SHA256.hexdigest(payload)
      else Digest::SHA256.hexdigest(JSON.generate(canonical(payload.as_json)))
      end
    end

    # What an approval's words call the record: its code, or the name a door has on Portas, or its class and id.
    def label_of(approvable)
      approvable.try(:code) || approvable.try(:title) || "#{approvable.class.name}##{approvable.id}"
    end

    # The relayed answer is the owner's literal yes, or `gate_required`: a gate asks it before the act, as granting does.
    # `action` names the act the relay would have carried, so the refusal speaks of it — `approval_granted` for a
    # grant, the command's name for a gate's, the run's action for a door run's — never a wrong verb.
    def refuse_unless_literal(action: "approval_granted")
      answer = Current.quote.to_s.squish.downcase

      if WORDS.exclude?(answer)
        received = answer.length <= ECHO_LIMIT ? I18n.t("approvals.refusals.received", value: answer) : I18n.t("approvals.refusals.received_other")
        raise Brain::Error::GateRequired, I18n.t("approvals.refusals.literal", action:, received:)
      end
    end

    # Keys sorted at every depth (Brain 2's json.dumps(sort_keys=True)), so the same structure has one digest, and a
    # gate's dialog shows a payload in the order its digest reads it.
    def canonical(value)
      case value
      when Hash then value.to_h { |key, item| [ key.to_s, canonical(item) ] }.sort.to_h
      when Array then value.map { canonical(it) }
      else value
      end
    end

    private
      def why_none(given, same)
        if same.spent.where(withdrawn_at: nil).exists?
          :spent
        elsif given.active.exists?
          :payload_changed
        else
          :required
        end
      end

      def refuse_via(via)
        unless VIAS_OF_VOICE.fetch(Current.voice).include?(via)
          raise refusal(:granted, :via_invalid, field: :via, value: via, vias: VIAS_OF_VOICE.fetch(Current.voice).join(", "))
        end
      end
  end

  def withdraw(prov: nil, source: nil)
    refuse_to(:withdrawn, :already_withdrawn) if withdrawn?

    transaction do
      update!(withdrawn_at: Current.time)
      track_event :withdrawn, prov:, source:, particulars: state
    end
  end

  def withdrawn?
    withdrawn_at.present?
  end

  def binds?(payload)
    payload_digest == self.class.digest(payload)
  end

  # The last run of a door under it, when nothing confirms what it wrote: its register row, whose `attempt` says how it
  # failed, or is nil when the agent never answered. Whoever starts another shows it to the owner first (spec/06 §2).
  def unsettled_run
    last = EgressEntry.door_runs.where(approval: self).last
    last unless last&.attempt&.ok?
  end

  # What the events record of the approval.
  def state
    { approvable: self.class.label_of(approvable), command:, via:, payload_digest: }.compact
  end
end

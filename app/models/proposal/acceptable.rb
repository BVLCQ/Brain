# Accepting a proposal is the owner's act (ADR-0003 class 3): in his session, which is his approval (Brain 2's implicit
# approval, #21), or through an agent relaying his words. It applies the proposal's effect on its task in the same
# transaction: `fechar-acao` closes it, `descartar-acao` drops it as a duplicate, `unificar-acao` merges it, and
# `reestimar` sets the new effort, and `mudar-prazo` makes its date the task's firm one; `mudar-decisao` makes its change on its record. The other kinds record the
# acceptance only: a plan change still goes through the structural gate (P1-13), and a `framework` issue through its
# door. The effect is undone by its task's own inverse (reopen, unmerge, edit back).
#
# Batch accept (D-08) takes proposals only, never a door or an item that needs its own decision, and accepts each one
# alone: one event per item, and a refused item does not stop the others.
module Proposal::Acceptable
  extend ActiveSupport::Concern

  # The doors' codes (spec/02 §1): exports, focus plans and feedback issues, and Brain 2's messages.
  DOOR_PREFIXES = %w[ MSG PUB FOCUS FB ].freeze

  # What accepting does on its task, by the command that does the same, whose switch answers for it too (Autonomy::Limits). A change to
  # what the owner decided answers by its own act (`mudar-decisao`).
  EFFECTS = { "fechar-acao" => "actions.close", "descartar-acao" => "actions.drop", "unificar-acao" => "actions.merge", "mudar-prazo" => "actions.update",
    "reestimar" => "actions.update", "mudar-decisao" => nil }.freeze

  BatchResult = Data.define(:accepted, :failed)

  included do
    acts :accepted, as: :owner_act, irreversible: "an accepted proposal stays accepted: its effect is undone on its task"
  end

  class_methods do
    # The event of the owner's latest yes to one of these sentences, or nil: what an agent was told to ask him, word for
    # word, so nothing is read into another text of its own (D-11).
    def agreement(*sentences)
      yeses = where(kind: "outro", status: "aceita").select { |asked| sentences.any? { Folding.same_words?(asked.summary, it) } }
        .flat_map { it.owner_events("proposal_accepted") }
      # With the switch of the act off (D-14), a yes an agent relayed frees it no more than the same words with the act would.
      yeses = yeses.select { it.presence == "owner" } if Current.limit && !Current.limit.on?
      yeses.max_by(&:id)
    end

    # Brain 2's `review accept <codes…>`. Codes come in any form; the queue's duplicate pairs as `DUPE:TASK-…:TASK-…`.
    # Returns the accepted proposals, and each refused code with its status (`rejected_door`, `rejected_kind`, `error`)
    # and why. A block runs inside each item's own transaction, around its acceptance, which it yields to: the command
    # layer compares there what the owner saw with what is there now and takes that item's approval (a ticket approves one
    # approvable, P3-08), and a refusal it raises refuses that item alone.
    def accept_batch(codes, prov: nil, source: nil, occurred_on: nil, &around)
      require_owner_gate(:accepted, :owner_only)

      Array(codes).filter_map { review_code(it) }.uniq.each_with_object(BatchResult.new(accepted: [], failed: [])) do |code, result|
        proposal = find_by(code:) if Codes.split(code)&.first == "PROP"

        if (status = batch_refusal(code, proposal))
          result.failed << { code:, status:, error: I18n.t(status, scope: "proposals.batch") }
        elsif proposal.nil?
          result.failed << { code:, status: "error", error: I18n.t("proposals.batch.not_found", value: code) }
        else
          begin
            transaction(requires_new: true) do
              acceptance = -> { proposal.accept(prov:, source:, occurred_on:) }
              around ? around.call(proposal, &acceptance) : acceptance.call
            end
            result.accepted << proposal
          rescue Brain::Error, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound => error
            result.failed << { code:, status: "error", error: error.message }
          end
        end
      end
    end

    private
      def review_code(value)
        value = value.to_s.strip

        if value.upcase.start_with?("DUPE:")
          "DUPE:" + value.split(":", 3).drop(1).map { Codes.parse(it) || it }.join(":")
        elsif value.present?
          Codes.parse(value) || value
        end
      end

      # A door, and an item that needs its own decision: anything but a proposal, and a reestimate, whose new effort the
      # owner gives with it (Brain 2's proposal.accept form asks it), so a batch would accept it with no effect.
      def batch_refusal(code, proposal)
        prefix = Codes.split(code)&.first

        if prefix.in?(DOOR_PREFIXES) || proposal&.door?
          "rejected_door"
        elsif prefix != "PROP" || proposal&.needs_effort?
          "rejected_kind"
        end
      end
  end

  # What accepting it would write, written nowhere (Proposal::Acceptance), or the refusal: what the model refuses needs
  # nobody's yes. `deciding` are the codes of the proposals a batch decides before this one.
  # Accepting is the owner's, so it is worked out as his act whoever asks (`review.queue`).
  # Its evidence is part of what he reads, so his ticket holds it too: evidence added meanwhile asks him again.
  def acceptance_plan(how: nil, effort: nil, deciding: [])
    refuse_unacceptable
    decided = { deciding: [ code, *deciding ], by_owner: true }

    if kind == "unificar-acao" && target && into
      Proposal::Acceptance.new(effect: acceptance, evidence:, merge: target.merge_plan(into:, reason: summary, **decided))
    else
      Proposal::Acceptance.new(effect: acceptance, evidence:, settlements: target ? settled_by_effect(effort, except: decided[:deciding], by_owner: true) : [],
        how: (closing_text(how) if kind == "fechar-acao"), reason: (summary if kind == "descartar-acao"))
    end
  end

  def accept(how: nil, effort: nil, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:accepted, :owner_only)
    refuse_unacceptable
    authorize_relayed_yes

    transaction do
      effect = self.effect
      update!(status: "aceita", closed_on: occurred_on || Current.today)
      track_event :accepted, prov:, source:, occurred_on:, particulars: { effect:, how:, effort: }.compact_blank
      apply_effect(how:, effort:, prov:, source:, occurred_on:)
    end
  end

  # An agent that brings his yes to a proposal, alone or in a batch, brings one to accepting it and one to what accepting does.
  def authorize_relayed_yes
    Autonomy::Policy.authorize_carried("proposals.accept")
    Autonomy::Policy.authorize_carried(limit_of_effect) if EFFECTS.include?(kind)
  end

  def accepted?
    status == "aceita"
  end

  # A proposal about a task that closed since: accepting it is refused.
  def target_closed?
    kind.in?(Proposal::TASK_KINDS) && target.present? && !target.open?
  end

  # A reestimate is accepted with the new effort the owner gives (Brain 2's proposal.accept form: `effort`, required for
  # `reestimar`): alone, never in a batch.
  def needs_effort?
    kind == "reestimar"
  end

  private
    def refuse_unacceptable
      refuse_to(:accepted, :not_open, status:) unless pending?
      refuse_to(:accepted, :target_closed, target: target.code, status: target.status) if target_closed?
      if kind == "mudar-decisao"
        refuse_to(:accepted, :change_out_of_use) if change.nil?
        refuse_to(:accepted, change.record.is_a?(ExtensionRecord) && !change.record.page? ? :change_moves_no_page : :change_moves, fields: change.extras_names.join(" e ")) if change&.extras.present?
        refuse_to(:accepted, :change_decided_since) unless change&.stands?
      end
    end

    def limit_of_effect
      command = EFFECTS.fetch(kind)
      command || change && Autonomy::Limits.of_act("#{change.record.class.event_prefix}_#{change.verb}")
    end

    # How the task closed: his words, or the proposal's.
    def closing_text(how) = how.presence || summary

    # What `apply_effect` will settle, by what it does to the task. An effort, or a date, it has already records nothing.
    def settled_by_effect(effort, **act)
      case kind
      when "fechar-acao" then target.settled_by_closing(**act)
      when "descartar-acao" then target.settled_by_dropping(duplicate_of: into, **act)
      when "mudar-prazo" then due_on == target.due_on && !target.due_suggested? && target.due_reason.nil? ? [] : target.settled_by_touching(dues: { target => due_on }, **act)
      when "reestimar" then effort && Effort.parse(effort) == target.effort_minutes ? [] : target.settled_by_touching(**act)
      else []
      end
    end

    def apply_effect(how:, effort:, **provenance)
      case kind
      when "fechar-acao" then target&.close(how: closing_text(how), **provenance)
      when "descartar-acao" then target&.drop(reason: summary, duplicate_of: into, **provenance)
      when "unificar-acao" then target&.merge(into:, reason: summary, **provenance)
      when "mudar-prazo" then target&.set_due(due_on, **provenance)
      when "mudar-decisao" then change.make(**provenance)
      when "reestimar" then target&.edit(effort:, **provenance) if effort.present?
      end
    end
end

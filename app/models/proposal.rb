# A guess an agent puts to the owner (`PROP-0031`; Brain 2's `proposal`): without a hard signal, the agent does not
# act, it proposes (spec/07 §3). Opening one is a fact, so an agent names its source (C-05). The owner accepts it,
# which applies its effect on the task, or rejects it with a reason; anyone may let it expire; and the proposals the
# owner settled by acting himself are swept (Proposal::Sweepable). A rejected proposal is not proposed again without
# new evidence.
#
# The target is a task for the task kinds (and a task code given to any kind finds its task); for the others, a code
# Brain does not hold as a task yet (a plan node until P1-13) stays as `target_code`. `into` is the task that stays,
# for the duplicate kinds only.
class Proposal < ApplicationRecord
  include Codeable, Eventable, Refusable
  include Acceptable, Rejectable, Sweepable

  self.code_prefix = "PROP"

  # Brain 2's schema.PROPOSAL_KINDS, and Brain 3's `mudar-prazo`: an agent's date for a task whose date is the owner's
  # (Q-39), which waits here beside his (Task::Dueable#suggest_due opens it).
  KINDS = %w[ fechar-acao atualizar-acao mudar-prazo descartar-acao unificar-acao mudar-plano reestimar framework outro ].freeze
  TASK_KINDS = %w[ fechar-acao atualizar-acao mudar-prazo descartar-acao unificar-acao reestimar ].freeze
  DUPLICATE_KINDS = %w[ descartar-acao unificar-acao ].freeze
  # The kinds whose acceptance records the owner's yes and changes nothing by itself (spec/02): an update, a plan change
  # (which still goes through the structural gate) and anything else.
  RECORD_ONLY_KINDS = %w[ atualizar-acao mudar-plano outro ].freeze
  # What an agent proposes by itself (`proposals.propose`): a date goes with the task's edit, which proposes it, and a
  # public issue through its door.
  PROPOSABLE = (KINDS - %w[ mudar-prazo framework ]).freeze
  # `obsoleta` is a proposal that expired, or that Brain 2 superseded with no outcome.
  STATUSES = %w[ aberta aceita rejeitada obsoleta ].freeze

  facts :opened
  acts :opened, as: :fact, undo: ->(event, **provenance) { expire(reason: event.undo_reason, **provenance) }

  belongs_to :target, class_name: "Task", optional: true
  belongs_to :into, class_name: "Task", optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :summary, :proposed_on, presence: true

  scope :pending, -> { where(status: "aberta") }
  scope :about, ->(task) { where(target: task).or(where(into: task)) }

  class << self
    # The open proposals as Brain 2's view model lists them (`brain_overview`): the oldest first, each as its brief.
    def open_briefs
      pending.order(:code).map(&:brief)
    end

    # Brain 2's `proposal add`. The target and `into` are given as tasks or as any form of their codes. `due_on` is the
    # date a `mudar-prazo` proposes, and only it.
    def propose(kind:, summary:, target: nil, into: nil, evidence: nil, issue_title: nil, issue_body: nil, due_on: nil, prov: nil, source: nil,
      occurred_on: nil)
      raise refusal(:opened, :kind_invalid, field: :kind, value: kind) unless kind.in?(KINDS)
      raise ArgumentError, "a mudar-prazo proposal carries its date, and no other kind has one" if (kind == "mudar-prazo") != due_on.present?
      refuse_issue_texts(kind, issue_title, issue_body)
      target, target_code = target_for(kind, target)
      into = into_for(kind, target, into)
      # Whether a date may come back is the task's to say (Task::Dueable#due_turned_down?).
      refuse_rejected_before(kind:, target:, into:, target_code:, summary:, evidence:, source:) unless kind == "mudar-prazo"

      transaction do
        proposal = create!(kind:, summary:, target:, target_code:, into:, evidence:, issue_title:, issue_body:,
          proposed_on: occurred_on || Current.today)
        event = proposal.track_event :opened, prov:, source:, occurred_on:, particulars: { after: { **proposal.state, due_on: }.compact }
        proposal.tap { it.update!(prov: event.prov, source: event.source) }
      end
    end

    # The open proposal that already asks this of the same record, in the same words, or nil: an agent's next round finds it
    # instead of asking again.
    def standing(kind:, summary:, target: nil, into: nil)
      about = [ target, into ].map { Codes.parse(it) || it.to_s.strip.presence }

      pending.where(kind:).includes(:target, :into).find do
        [ it.target&.code || it.target_code, it.into&.code ] == about && Folding.fold(it.summary) == Folding.fold(summary)
      end
    end

    # The pairs of tasks a duplicate proposal of any status already put to the owner: Brain 2 counts them as judged.
    def duplicate_pairs
      where(kind: DUPLICATE_KINDS).where.not(target_id: nil).where.not(into_id: nil).pluck(:target_id, :into_id).to_set { Set[*it] }
    end

    private
      # The `framework` kind carries the public text that becomes an issue if the owner accepts it, and only it does.
      def refuse_issue_texts(kind, issue_title, issue_body)
        if kind == "framework"
          { issue_title:, issue_body: }.each do |field, text|
            raise refusal(:opened, :issue_required, field:, value: field) if text.blank?
          end
        elsif issue_title.present? || issue_body.present?
          raise refusal(:opened, :issue_framework_only, field: :issue_title)
        end
      end

      def target_for(kind, value)
        value = value.code if value.is_a?(ActiveRecord::Base) && !value.is_a?(Task)

        if value.is_a?(Task) || Codes.split(value)&.first == "TASK"
          [ Task.find_task(value), nil ]
        elsif value.blank?
          [ nil, nil ]
        elsif kind.in?(TASK_KINDS)
          raise refusal(:opened, :target_not_task, field: :target, kind:, value:)
        else
          [ nil, Codes.parse(value) || value.to_s.strip ]
        end
      end

      # The duplicate kinds name two open tasks, the duplicate (target) and the one that stays, and one open proposal
      # per pair.
      def into_for(kind, target, value)
        if kind.in?(DUPLICATE_KINDS)
          into = value.is_a?(Task) ? value : Task.find_by(code: Codes.parse(value))
          raise refusal(:opened, :duplicate_pair, field: :into, kind:) unless target && into && target != into
          raise refusal(:opened, :duplicate_open, kind:, target: target.code, into: into.code) unless target.open? && into.open?

          if (other = pending.where(kind: DUPLICATE_KINDS).find_by(target: [ target, into ], into: [ target, into ]))
            raise refusal(:opened, :duplicate_proposed, kind:, target: target.code, into: into.code, other: other.code)
          end
          into
        elsif value.present?
          raise refusal(:opened, :into_duplicates_only, field: :into)
        end
      end

      # The same proposal, rejected before, comes back only with evidence it did not have: another text, or the same
      # text from another source. A proposal with no target is the same when its summary is.
      def refuse_rejected_before(kind:, target:, into:, target_code:, summary:, evidence:, source:)
        rejected = where(status: "rejeitada", kind:, target:, into:, target_code:).order(:code).to_a
        rejected.select! { Folding.fold(it.summary) == Folding.fold(summary) } if target.nil? && target_code.nil?

        if (same = rejected.find { it.same_evidence?(evidence, source) })
          raise refusal(:opened, :rejected_before, field: :evidence, other: same.code, reason: same.reason)
        end
      end
  end

  def pending?
    status == "aberta"
  end

  # The date a `mudar-prazo` proposes: its opening event keeps it, which nothing changes (ADR-0001).
  def due_on
    if kind == "mudar-prazo"
      @due_on ||= events.where(action: "proposal_opened").order(:id).first&.particulars&.dig("after", "due_on")&.to_date
    end
  end

  # A proposal that opens an issue in public leaves the machine: it is a door, approved alone (D-08).
  def door?
    kind == "framework"
  end

  def same_evidence?(evidence, source)
    Folding.fold(self.evidence) == Folding.fold(evidence) && (source.blank? || self.source == source)
  end

  # What accepting it does, in plain words (Brain 2's review._proposal_diff); once accepted, what it did, as its event
  # keeps it: the task has changed since.
  def effect
    (accepted_effect if accepted?) || effect_now
  end

  def accepted_effect
    events.where(action: "proposal_accepted").order(:id).last&.particulars&.fetch("effect", nil)
  end

  def records_only?
    kind.in?(RECORD_ONLY_KINDS)
  end

  # What accepting it does, as the owner reads it before he accepts ("Se aceitar: …"): its effect, or, for a kind whose
  # acceptance changes nothing, that it only records his yes, with what the agent proposed.
  def acceptance
    records_only? ? I18n.t("proposals.effects.recorded", effect:) : effect
  end

  # The proposal as a Revisão item (E-09, spec/04 §5). Doors are never accepted in a batch (D-08), nor a reestimate,
  # which takes the new effort with it.
  def review_item
    ReviewQueue::Item.new(kind: "proposal", code:, title: summary, why: evidence, effect: acceptance, prov:, source:,
      occurred_on: proposed_on, batch_acceptable: !door? && !needs_effort?, door: door?, record: self)
  end

  # Brain 2's brief of a proposal (its view model's `proposals[]`): what it asks, of what task, into what, on what
  # evidence and when, and the issue it would open. `target` is a task's code, or the code Brain does not hold yet.
  # Brain 2's `text_sha`, the hash its feedback gate bound an approval to, is not kept (P-07).
  def brief
    { id: code, kind:, summary:, target: target&.code || target_code, into: into&.code, evidence:, date: proposed_on, issue_title:, issue_body: }
  end

  # What the events record as the proposal's state.
  def state
    { kind:, summary:, target: target&.code || target_code, into: into&.code, evidence:, issue_title:, issue_body: }.compact
  end

  private
    def effect_now
      case kind
      when "fechar-acao" then target && effect_text(:close)
      when "descartar-acao" then target && effect_text(into ? :drop_duplicate : :drop)
      when "unificar-acao" then target && into && effect_text(:merge)
      when "atualizar-acao", "reestimar" then target && effect_text(:update)
      when "mudar-prazo" then target && effect_text(due_effect)
      when "mudar-plano" then effect_text(:plan)
      when "framework" then effect_text(:issue)
      end || summary
    end

    # A date no longer waiting is no longer in place of anything: the task's date is another by now.
    def due_effect
      if pending?
        target.due_on ? :due_instead : :due
      else
        :due_settled
      end
    end

    def effect_text(key)
      I18n.t(key, scope: "proposals.effects", target: target && I18n.t("proposals.effects.task", code: target.code, title: target.title),
        into: into&.code, summary:, title: issue_title, body: issue_body, due: target&.due_on&.strftime("%d/%m/%Y"))
    end
end

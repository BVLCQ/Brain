# A goal or a project: a node of the planning tree the owner curates (K-01, C-09; Brain 2's planning.py and the
# `plan` commands). Its structure changes only behind the gate, and each change leaves a PlanChange (D-04). Its
# progress is computed from its deliverables, with what the owner declared shown beside it, never in its place. It is
# removed only while nothing refers to it, and its code is never given to another (C-04).
module PlanNode
  extend ActiveSupport::Concern
  include Restorable

  STATUSES = %w[ ativo congelado depois finalizado ].freeze
  # Brain 2's older names, read on input and never stored (planning.STATUS_ALIAS).
  STATUS_ALIASES = { "fechado" => "finalizado", "fechada" => "finalizado", "ativa" => "ativo", "congelada" => "congelado" }.freeze
  # Shaping the tree is not history: as Brain 2's `plan remove` ignores `plan.changed`, these never keep a node.
  STRUCTURAL_ACTIONS = %w[ goal_added goal_revised goal_removed goal_export_folder_changed project_added project_revised project_removed
    deliverable_added deliverable_revised ].freeze
  # Nor is the owner's approval of a change (the gate's, P3-04, which names the event it approves, and so the node's code):
  # what it approves is history, or shaping the tree, on its own.
  APPROVAL_ACTIONS = %w[ approval_granted approval_withdrawn ].freeze
  # The fields of a node that hold a text somebody wrote; the others hold a word of Brain's, a date or a slug.
  TEXTS = %i[ title why ].freeze
  # The events that name one of the codes, as their own or as a value or a key of their particulars. One pass over the events
  # however many codes there are: a tree has up to 200, and this runs while the undo holds the write lock.
  CITING = <<~SQL.squish.freeze
    events.code IN (:codes) OR CASE WHEN events.particulars LIKE '%"GOAL-%' OR events.particulars LIKE '%"PROJ-%'
      THEN EXISTS (SELECT 1 FROM json_tree(events.particulars) WHERE atom IN (:codes) OR key IN (:codes)) END
  SQL

  included do
    # Class 3 (ADR-0003): creating, changing or closing a goal or a project, and declaring its progress, are the
    # owner's. Each inverse goes back through the gate, so it is the owner's too.
    acts :added, as: :owner_act, undo: ->(event, **) { remove(reason: event.undo_reason) }
    acts :revised, as: :owner_act, undo: ->(event, **) { revise(reason: event.undo_reason, **event.particulars.fetch("before").symbolize_keys) }
    acts :removed, as: :owner_act, brings_back: true, undo: ->(event, **) { put_back(event) }
    acts :progress_declared, as: :owner_act, undo: ->(event, **) {
      retract_progress(progress_declarations.find_by(id: event.particulars["declaration_id"]))
    }
    acts :progress_retracted, as: :owner_act, undo: ->(event, **) {
      before = event.particulars.fetch("before")
      declare_progress(before.fetch("pct"), note: before["note"], occurred_on: Date.iso8601(before.fetch("declared_on")))
    }

    has_many :progress_declarations, as: :node, dependent: :destroy

    validates :title, presence: true
    validates :status, inclusion: { in: STATUSES }

    scope :active, -> { where(status: "ativo") }
  end

  class_methods do
    def find_node(value)
      value.is_a?(self) ? value : find_by_code!(value)
    end

    def plan_refusal(verb, key, field: nil, **interpolations)
      Brain::Error::Validation.new(I18n.t(key, scope: "planning.refusals", action: "#{model_name.element}_#{verb}", **interpolations),
        field: field&.to_s)
    end

    # A title is one line, not empty (Brain 2's planning._clean).
    def planned_title(verb, value)
      title = value.to_s.strip
      Brain::OneLine.of?(title) ? title : raise(plan_refusal(verb, :title_invalid, field: :title))
    end
  end

  # Records a structural change: its PlanChange, and the node's event that names it. Behind the gate, always.
  def record_structure(verb, diff:, reason:, evidence: nil, particulars: {})
    PlanChange.gate(plan_action(verb))

    change = PlanChange.record(node: self, kind: verb.to_s, diff:, reason:, evidence:)
    track_event verb, particulars: { diff:, reason:, evidence: change.evidence, approval: change.approval, plan_change_id: change.id }
      .merge(particulars).compact
  end

  # Brain 2's `plan edit` of a goal or a project: what changed goes in the diff, before and after. A revision that
  # changes nothing records nothing. Its inverse is the revision back to the `before` it records.
  def revise(reason: nil, evidence: nil, **changes)
    changes.assert_valid_keys(*self.class::EDITABLE)
    PlanChange.gate(plan_action(:revised))

    transaction do
      draft = revision(**changes)

      if draft.changed?
        assign_revision(changes)
        save!
        record_structure :revised, diff: draft.diff, reason: reason.presence || I18n.t("planning.reasons.revised", code:), evidence:,
          particulars: { before: draft.before, after: draft.after }
      end
    end
  end

  # What a revision would change, worked out on a copy and written nowhere: the structural gate's dialog shows it before
  # the owner approves, and `revise` records the same diff. Refuses what `revise` would refuse (a title, a status, an
  # owner), so a change that cannot be made never asks for a reason.
  def revision(**changes)
    changes.assert_valid_keys(*self.class::EDITABLE)

    revised = dup.tap { it.send(:assign_revision, changes) }
    before, after = state, revised.state
    changed = before.keys.reject { before[it] == after[it] }
    # To end it is what Fechar does, whose own switch answers too (D-14).
    Autonomy::Policy.authorize_carried("plan.close_goal") if after[:status] == "finalizado" && changed.include?(:status)
    changes = changed.map { Gate::Line.say("planning.diff.change", field: Gate::Line.say("planning.diff.fields.#{it}"), before: shown(it, before[it]), after: shown(it, after[it])) }

    PlanChange::Draft.of((Gate::Line.say("planning.diff.revised", code: Gate::Line.id(code), changes: Gate::Line.join(changes, "; ")) if changed.any?),
      before: before.slice(*changed), after: after.slice(*changed))
  end

  # Brain 2's `plan remove`: the node goes with what lives inside it, only while none of it has history. With history,
  # the way out of sight is a status (finalizado, congelado, depois). The codes stay taken. Its event keeps the node and all
  # that went with it, and its inverse puts them back as they were, under their own codes (Restorable).
  def remove(reason: nil, evidence: nil)
    draft = removal
    PlanChange.gate(plan_action(:removed))

    transaction do
      record_structure :removed, diff: draft.diff, reason: reason.presence || I18n.t("planning.reasons.removed", code:), evidence:,
        particulars: { before: draft.before, removed: inside_codes, inside: (inside if inside_codes.any?) }.compact_blank
      destroy!
    end
  end

  # What removing the node would record, written nowhere, or the refusal when it has history: the structural gate's
  # dialog shows it, so a removal that cannot be made never asks for a reason.
  def removal
    refuse_plan(:removed, :has_history) if history?

    PlanChange::Draft.of(about(:removed), before: state)
  end

  # What happened to the node or to what lives inside it, or cites them: a task, a decision, a win, a document, a
  # declared progress, or any event (beyond shaping the tree) that names one of their codes.
  def history?
    projects, deliverables = subtree
    codes = [ code, *projects.map(&:code), *deliverables.map(&:code) ].uniq

    Task.where(project: projects).or(Task.where(deliverable: deliverables)).exists? ||
      Decision.where(project: projects).exists? ||
      Win.where(ref_type: "Project", ref_id: projects.map(&:id)).or(Win.where(ref_type: "Deliverable", ref_id: deliverables.map(&:id))).exists? ||
      ProgressDeclaration.where(node: [ self, *projects ].uniq).exists? ||
      codes.any? { Artifact.of_project(it).or(Artifact.of_deliverable(it)).exists? } ||
      events_citing(codes).exists?
  end

  def progress
    Progress.of(plan_deliverables)
  end

  # The owner's own reading of the progress (Brain 2's `progress.declared`): the latest, shown beside the computed one.
  def declared_progress
    progress_declarations.order(:declared_on, :id).last
  end

  # Brain 2's `progress <node> <pct>`: the owner's, in person or relayed. Its inverse is retracting it.
  def declare_progress(pct, note: nil, occurred_on: nil)
    PlanChange.gate(plan_action(:progress_declared))
    pct = declared_pct(pct)

    transaction do
      declaration = progress_declarations.create!(pct:, note: note.to_s.strip.presence, declared_on: occurred_on || Current.today)
      track_event :progress_declared, occurred_on:, particulars: declaration.state.merge(computed: progress.pct, declaration_id: declaration.id).compact
      declaration
    end
  end

  def retract_progress(declaration = declared_progress, occurred_on: nil)
    PlanChange.gate(plan_action(:progress_retracted))
    refuse_plan(:progress_retracted, :nothing_declared) unless declaration && declaration.node == self

    transaction do
      declaration.destroy!
      track_event :progress_retracted, occurred_on:, particulars: { before: declaration.state }
    end
  end

  private
    def plan_action(verb)
      "#{model_name.element}_#{verb}"
    end

    def refuse_plan(verb, key, **interpolations)
      raise self.class.plan_refusal(verb, key, code:, **interpolations)
    end

    def revised_status(value)
      status = Folding.fold(value)
      status = STATUS_ALIASES.fetch(status, status)
      status.in?(STATUSES) ? status : refuse_plan(:revised, :status_invalid, field: :status, value:, statuses: STATUSES.join(", "))
    end

    # A field's value in a diff: a title and a why are text he or an agent wrote; the others, Brain's own words.
    def shown(field, value)
      if value.blank? then Gate::Line.say("planning.empty")
      elsif field.to_sym == :horizon then Gate::Line.join([ Date.iso8601(value) ])
      else field.to_sym.in?(PlanNode::TEXTS) ? value.to_s : Gate::Line.id(value.to_s)
      end
    end

    def subtree_codes
      projects, deliverables = subtree
      [ code, *projects.map(&:code), *deliverables.map(&:code) ].uniq
    end

    # The history told of these codes. A mark that undoes another event tells none of its own: what it undoes does, when it is
    # history. So a deliverable whose addition was undone, which cancels it since none is ever removed, leaves none.
    def events_citing(codes)
      Event.where(CITING, codes:).where.not(action: STRUCTURAL_ACTIONS + APPROVAL_ACTIONS)
        .where("events.action <> 'deliverable_marked' OR events.undoes_event_id IS NULL")
    end

    def declared_pct(value)
      pct = value.is_a?(Integer) ? value : (Integer(value, 10) if value.is_a?(String) && value.strip.match?(/\A[0-9]+\z/))
      pct&.between?(0, 100) ? pct : refuse_plan(:progress_declared, :pct_invalid, field: :pct)
    end
end

# A project (`PROJ-3`, no padding) under a goal, with an owner and the deliverables it hands over, numbered in its own
# sequence (`PROJ-3.1`). Adding, revising, closing (`finalizado`) and removing one are structural: behind the gate
# (PlanNode). Its deliverables are not: adding or revising them needs no approval (Brain 2's `plan add-deliverable`).
class Project < ApplicationRecord
  include Codeable, Eventable, Refusable
  include PlanNode, Trackable

  self.code_prefix = "PROJ"

  EDITABLE = %i[ title status owner ].freeze

  belongs_to :goal
  belongs_to :owner, class_name: "Person", optional: true
  has_many :deliverables, dependent: :destroy
  has_many :tasks, dependent: :restrict_with_exception
  has_many :decisions, dependent: :restrict_with_exception
  has_many :wins, as: :ref, dependent: :restrict_with_exception

  # The inverse of a removal (PlanNode#remove): the project as the event kept it, under its goal and a new code, with
  # its status.
  def self.add_again(before, reason:)
    transaction do
      Goal.find_node(before.fetch("goal")).add_project(title: before.fetch("title"), owner: before["owner"], reason:)
        .tap { it.revise(status: before.fetch("status"), reason:) }
    end
  end

  # Brain 2's `plan add-deliverable`: a weight from 1, and a due date as people type it.
  def add_deliverable(title:, due: nil, weight: 1, prov: nil, source: nil, occurred_on: nil)
    transaction do
      deliverable = deliverables.create!(title: Deliverable.planned_title(:added, title), due_on: DueDate.parse(due),
        weight: Deliverable.planned_weight(:added, weight))
      deliverable.track_event :added, prov:, source:, occurred_on:, particulars: { after: deliverable.snapshot.compact }
      deliverable
    end
  end

  # A deliverable added behind the structural gate (an opportunity's promotion, Brain 2's `opportunity promote --level
  # deliverable`): the same deliverable, with the PlanChange that records the owner's approval, as Brain 2 wrote its
  # PLANNING/log.md line.
  def plan_deliverable(title:, reason: nil, evidence: nil)
    PlanChange.gate("deliverable_added")

    transaction do
      deliverable = add_deliverable(title:)
      PlanChange.record(node: deliverable, kind: "added", diff: I18n.t("planning.diff.deliverable_added", code: deliverable.code, project: code, title: deliverable.title),
        reason: reason.presence || I18n.t("planning.reasons.deliverable_added", project: code), evidence:)
      deliverable
    end
  end

  def plan_deliverables
    deliverables.sort_by(&:code_number)
  end

  # What the events record as before and after.
  def state
    { goal: goal.code, title:, status:, owner: owner&.slug }
  end

  private
    def subtree
      [ [ self ], deliverables.to_a ]
    end

    def assign_revision(changes)
      self.title = self.class.planned_title(:revised, changes[:title]) if changes.key?(:title)
      self.status = revised_status(changes[:status]) if changes.key?(:status)
      self.owner = changes[:owner].presence && Person.resolve(changes[:owner]) if changes.key?(:owner)
    end
end

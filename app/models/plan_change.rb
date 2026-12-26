# A structural change to the planning tree (Brain 2's `plan.changed` and its PLANNING/log.md line): adding, revising
# or removing a goal or a project. It keeps the diff, the reason, the evidence and the owner's approval: his own session,
# or an agent relaying him with his words as the quote (D-04, D-06, ADR-0003 class 3). The node is held by its code, so
# the change outlives a removed node, whose code is never given to another (C-04). The node records the change's event.
class PlanChange < ApplicationRecord
  KINDS = %w[ added revised removed ].freeze

  validates :node_code, :diff, :reason, :changed_on, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :approval_presence, inclusion: { in: %w[ owner agent ] }
  validates :approval_quote, presence: true, if: -> { approval_presence == "agent" }

  # How many of the latest changes Planejamento's history shows.
  LATEST = 8

  scope :chronologically, -> { order(:changed_on, :id) }

  class << self
    # The structural gate. Nobody present is refused (D-10); an agent alone, or the system, is sent to the owner.
    # Inside a served command of an extension it judges the caller (`Brain::Extensions.command_caller`), as the
    # command's own gate admitted them (P3-11b).
    def gate(action)
      caller = Brain::Extensions.command_caller

      if caller&.fetch(:presence) == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action:)
      elsif caller
        raise Brain::Error::GateRequired, I18n.t("planning.refusals.structural", action:) unless caller.fetch(:voice).in?(%w[ owner relay ])
      elsif Current.presence == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action:)
      elsif !Current.owner_voice?
        raise Brain::Error::GateRequired, I18n.t("planning.refusals.structural", action:)
      end
    end

    # The plan's latest changes, the newest first, removed nodes' included (K-01): what Planejamento's history shows.
    def latest(limit = LATEST)
      order(changed_on: :desc, id: :desc).limit(limit).to_a
    end

    # The changes the given events recorded (each structural event names its PlanChange), in order.
    def made_by(event_ids)
      where(id: Event.where(id: event_ids).filter_map { it.particulars["plan_change_id"] }).chronologically
    end

    # Approved by whoever Current says is speaking: the gate has already let only the owner's voice through. Inside a
    # served command the approval keeps the caller (their presence, their words, their actor), never the extension.
    def record(node:, kind:, diff:, reason:, evidence: nil)
      caller = Brain::Extensions.command_caller
      create!(node_code: node.code, kind:, diff:, reason:, evidence: evidence.presence, changed_on: Current.today,
        approval_presence: caller&.fetch(:presence) || Current.presence,
        approval_quote: caller&.fetch(:quote) || Current.quote,
        approval_actor: caller ? caller.fetch(:actor_name) : Current.actor_name)
    end
  end

  def relayed?
    approval_presence == "agent"
  end

  # What the change's event records of the approval.
  def approval
    { presence: approval_presence, quote: approval_quote, actor: approval_actor }.compact
  end

  # Brain 2's PLANNING/log.md line: `2026-12-14 · PROJ-5 projeto criado sob GOAL-1: … · motivo · evidência: — · aprovado: "…"`.
  def log_line
    I18n.t("planning.log_line", date: changed_on.iso8601, diff:, reason:, evidence: evidence.presence || I18n.t("planning.empty"),
      approval: approval_quote || I18n.t("planning.approved_in_session"))
  end
end

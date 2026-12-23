# Proposals the owner settled by acting himself (Brain 2's proposals.py): the agent proposed closing a task, and the
# owner closed it in the meantime. Every task change sweeps the open proposals about that task inside its own
# transaction (Task::Proposable, R01-16); `Proposal.sweep` catches up on any left behind, and sweeping twice changes
# nothing. The system records the outcome the owner's act implies, `proposal_superseded`: it is not his word, so it
# is never an acceptance or a rejection of his.
#
#   fechar-acao     task closed → aceita · dropped → rejeitada · the owner changed it and left it open → rejeitada
#   mudar-prazo     the owner gave the task that date → aceita · gave another, took it off, closed or dropped it → rejeitada
#   atualizar-acao  the owner changed it → aceita · closed or dropped first → rejeitada
#   descartar-acao / unificar-acao (target = the duplicate, into = the one that stays)
#                   duplicate dropped → aceita · closed → rejeitada · the one that stays closed first → rejeitada
module Proposal::Sweepable
  extend ActiveSupport::Concern

  SWEPT_KINDS = %w[ fechar-acao atualizar-acao mudar-prazo descartar-acao unificar-acao ].freeze

  included do
    acts :superseded, as: :fact, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }
  end

  class_methods do
    # Supersedes what is obsolete among the open proposals in scope, and returns them.
    def sweep(scope = all)
      swept(scope).filter_map(&:sweep)
    end

    # What an act about to run will settle, by the sweep's own rule and written nowhere (Task::Merge): each open proposal
    # about the tasks it records an event on, with the outcome it will have. `leaving` is the status the act leaves a task
    # in, `touching` the tasks it changes and `dues` the date it leaves each task whose date it changes with, both of which
    # count only when the owner is the one who acts (`by_owner`; an agent that reads the queue is shown what the owner's
    # yes would do). `except` are the codes of those already decided by then.
    def settled_by(tasks, leaving: {}, touching: [], dues: {}, except: [], by_owner: Current.owner_voice?)
      touching, dues = [], {} unless by_owner

      swept(about(tasks)).where.not(code: except).filter_map do |proposal|
        outcome = proposal.outcome(leaving:, touching:, dues:)
        [ proposal, outcome ] if outcome
      end
    end

    private
      def swept(scope)
        scope.pending.where(kind: SWEPT_KINDS).includes(:target, :into).order(:code)
      end
  end

  # Supersedes this proposal, as the system, when what the owner did settled it. Returns it, or nil.
  def sweep
    if pending? && (outcome = self.outcome)
      reason = obsolescence

      Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil) do
        transaction do
          update!(status: outcome, reason:, closed_on: Current.today)
          track_event :superseded, particulars: { reason:, outcome: }
        end
      end
      self
    end
  end

  # How the sweep ends this proposal, or nil when nothing settled it: the one rule, for the tasks as they stand or as an act
  # about to run will leave them (`settled_by`).
  def outcome(leaving: {}, touching: [], dues: {})
    ends, stays = [ target, into ].map { leaving.fetch(it, it.status) if it }

    if kind.in?(Proposal::DUPLICATE_KINDS)
      duplicate_outcome(ends, stays) if ends && stays
    elsif kind.in?(SWEPT_KINDS) && ends
      task_outcome(ends, touching, dues)
    end
  end

  private
    def duplicate_outcome(ends, stays)
      if !ends.in?(Task::OPEN_STATUSES)
        ends == "descartada" ? "aceita" : "rejeitada"
      elsif !stays.in?(Task::OPEN_STATUSES)
        "rejeitada"
      end
    end

    def task_outcome(ends, touching, dues)
      if !ends.in?(Task::OPEN_STATUSES)
        kind == "fechar-acao" && ends == "fechada" ? "aceita" : "rejeitada"
      elsif kind == "mudar-prazo"
        date_outcome(dues)
      elsif owner_touch || (queued_since && target.in?(touching))
        kind == "atualizar-acao" ? "aceita" : "rejeitada"
      end
    end

    # Only what the owner does to the date settles a proposed date: accepted when it is that very one.
    def date_outcome(dues)
      if owner_touch || (queued_since && dues.key?(target))
        dues.fetch(target, target.due_on) == due_on ? "aceita" : "rejeitada"
      end
    end

    # Why the proposal is settled, as its event and its page say it.
    def obsolescence
      if target.open? && kind.in?(Proposal::DUPLICATE_KINDS)
        I18n.t("proposals.sweep.kept_closed", code: into.code, status: into.status)
      elsif target.open?
        I18n.t("proposals.sweep.owner_touched", code: target.code, seq: owner_touch.id)
      else
        closure = target.closure unless kind.in?(Proposal::DUPLICATE_KINDS)
        on = closure ? I18n.t("proposals.sweep.closed_on", date: closure.closed_on.iso8601) : ""
        I18n.t("proposals.sweep.closed", code: target.code, status: target.status, on:)
      end
    end

    # The owner's latest change to the target since the proposal went in the queue, or to its date for one about the date. An
    # agent's own change, or the system's, settles nothing.
    def owner_touch
      if queued_since
        (kind == "mudar-prazo" ? target.owner_due_changes(since: queued_since) : target.owner_events(since: queued_since)).last
      end
    end

    # The event that last put it in the queue, by its id: its opening, or his putting it back. Only a change after it settles
    # anything.
    def queued_since
      events.where(action: %w[ proposal_opened proposal_reopened ]).maximum(:id)
    end
end

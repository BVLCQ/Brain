# Proposals the owner settled by acting himself (Brain 2's proposals.py): the agent proposed closing a task, and the
# owner closed it in the meantime. Every task change sweeps the open proposals about that task inside its own
# transaction (Task::Proposable, R01-16); `Proposal.sweep` catches up on any left behind, and sweeping twice changes
# nothing. The system records the outcome the owner's act implies, `proposal_superseded`: it is not his word, so it
# is never an acceptance or a rejection of his.
#
#   fechar-acao     task closed → aceita · dropped → rejeitada · the owner changed it and left it open → rejeitada
#   atualizar-acao  the owner changed it → aceita · closed or dropped first → rejeitada
#   descartar-acao / unificar-acao (target = the duplicate, into = the one that stays)
#                   duplicate dropped → aceita · closed → rejeitada · the one that stays closed first → rejeitada
module Proposal::Sweepable
  extend ActiveSupport::Concern

  SWEPT_KINDS = %w[ fechar-acao atualizar-acao descartar-acao unificar-acao ].freeze

  included do
    acts :superseded, as: :fact, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }
  end

  class_methods do
    # Supersedes what is obsolete among the open proposals in scope, and returns them.
    def sweep(scope = all)
      scope.pending.where(kind: SWEPT_KINDS).includes(:target, :into).order(:code).filter_map(&:sweep)
    end
  end

  # Supersedes this proposal, as the system, when what the owner did settled it. Returns it, or nil.
  def sweep
    reason, outcome = obsolescence if pending?

    if reason
      Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil) do
        transaction do
          update!(status: outcome, reason:, closed_on: Current.today)
          track_event :superseded, particulars: { reason:, outcome: }
        end
      end
      self
    end
  end

  private
    # [reason, outcome] when the owner settled the proposal.
    def obsolescence
      if kind.in?(Proposal::DUPLICATE_KINDS)
        duplicate_obsolescence
      elsif kind.in?(SWEPT_KINDS) && target
        task_obsolescence
      end
    end

    def duplicate_obsolescence
      if target && into
        if !target.open?
          [ I18n.t("proposals.sweep.closed", code: target.code, status: target.status, on: ""), target.dropped? ? "aceita" : "rejeitada" ]
        elsif !into.open?
          [ I18n.t("proposals.sweep.kept_closed", code: into.code, status: into.status), "rejeitada" ]
        end
      end
    end

    def task_obsolescence
      if !target.open?
        on = target.closure ? I18n.t("proposals.sweep.closed_on", date: target.closure.closed_on.iso8601) : ""
        done = kind == "fechar-acao" && target.closed?
        [ I18n.t("proposals.sweep.closed", code: target.code, status: target.status, on:), done ? "aceita" : "rejeitada" ]
      elsif (touch = owner_touch)
        [ I18n.t("proposals.sweep.owner_touched", code: target.code, seq: touch.id), kind == "atualizar-acao" ? "aceita" : "rejeitada" ]
      end
    end

    # The owner's latest change to the target since the proposal was opened: in his session, or relayed with his words.
    # An agent's own change, or the system's, settles nothing.
    def owner_touch
      if (opened = events.where(action: "proposal_opened").minimum(:id))
        later = target.events.where(id: opened.succ..)
        later.where(presence: "owner").or(later.where(presence: "agent").where.not(quote: [ nil, "" ])).order(:id).last
      end
    end
end

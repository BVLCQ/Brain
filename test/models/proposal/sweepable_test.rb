require "test_helper"

# Proposals the owner settled by acting himself (Brain 2's proposals.py; test_brain.py::ProposalSweepTests, R01-16).
class Proposal::SweepableTest < ActiveSupport::TestCase
  include TaskTestHelper

  AGENT = { prov: "observado", source: "SRC-0001" }.freeze

  setup do
    acting_as(:agent) do
      @close_forno = Proposal.propose(kind: "fechar-acao", summary: "Forno conferido", target: "TASK-0901", evidence: "foto", **AGENT)
      @update_novo = Proposal.propose(kind: "atualizar-acao", summary: "Prazo do forno novo", target: "TASK-0902", **AGENT)
      @close_cardapio = Proposal.propose(kind: "fechar-acao", summary: "Cardápio fechado", target: "TASK-0908", **AGENT)
    end
  end

  # test_closing_target_supersedes_in_same_batch
  test "closing the target supersedes its proposal in the same transaction, as the system" do
    acting_as(:owner) { tasks(:forno).close(how: "feito") }

    assert_equal %w[ task_closed proposal_superseded ], Event.where(id: Event.where(action: "task_closed").pick(:id)..).order(:id).pluck(:action)
    event = @close_forno.events.order(:id).last
    assert_equal [ "system", "system", nil, "sistema" ], [ event.presence, event.actor_kind, event.quote, event.prov ]
    assert_equal({ "reason" => "TASK-0901 já está fechada em 2026-12-14", "outcome" => "aceita" }, event.particulars)
    assert_equal [ "aceita", "TASK-0901 já está fechada em 2026-12-14" ], [ @close_forno.reload.status, @close_forno.reason ]
    assert_equal [ "aberta", "aberta" ], [ @update_novo.reload.status, @close_cardapio.reload.status ]
  end

  # test_owner_touch_after_proposal_supersedes
  test "the owner changing the target after the proposal supersedes it" do
    acting_as(:owner) { tasks(:forno_novo).edit(priority: "alta") }
    touch = tasks(:forno_novo).events.where(action: "task_updated").sole

    assert_equal [ "aceita", "o dono já mexeu em TASK-0902 depois da proposta (seq #{touch.id})" ], [ @update_novo.reload.status, @update_novo.reason ]
    assert_equal "aberta", @close_forno.reload.status
  end

  # test_outcome_follows_what_owner_did
  test "the outcome follows what the owner did" do
    acting_as(:owner) do
      tasks(:forno).drop(reason: "não era")
      tasks(:forno_novo).close(how: "feito")
      tasks(:cardapio).add_note("falta a sobremesa")
    end

    assert_equal %w[ rejeitada rejeitada rejeitada ], [ @close_forno, @update_novo, @close_cardapio ].map { it.reload.status }
    assert_equal "TASK-0901 já está descartada", @close_forno.reason
  end

  test "a relay of the owner's words counts as his change" do
    acting_as(:relay) { tasks(:cardapio).edit(priority: "normal") }

    assert_equal "rejeitada", @close_cardapio.reload.status
  end

  # test_agent_touch_does_not_supersede
  test "an agent's own change, or the system's, settles nothing" do
    acting_as(:agent) { tasks(:forno_novo).edit(priority: "alta", **AGENT) }
    acting_as(:system) { tasks(:cardapio).add_note("lembrete") }

    assert_equal [ "aberta", "aberta" ], [ @update_novo.reload.status, @close_cardapio.reload.status ]
  end

  # test_touch_before_proposal_does_not_supersede
  test "a change before the proposal settles nothing" do
    acting_as(:owner) { tasks(:das).edit(status: "fazendo") }
    proposal = acting_as(:agent) { Proposal.propose(kind: "atualizar-acao", summary: "x", target: "TASK-0904", **AGENT) }

    assert_empty Proposal.sweep
    assert_equal "aberta", proposal.reload.status
  end

  # test_sweep_catches_up_old_ledger_and_is_idempotent
  test "the sweep catches up on proposals left behind, once" do
    late = acting_as(:agent) { Proposal.propose(kind: "fechar-acao", summary: "Farinha comprada", target: "TASK-0906", **AGENT) }

    assert_equal [ late ], Proposal.sweep
    assert_empty Proposal.sweep
    assert_equal [ "aceita", "TASK-0906 já está fechada em 2026-12-09" ], [ late.reload.status, late.reason ]
  end

  # test_nightly_may_supersede
  test "Auto-sync closing a task still supersedes its proposal, as the system" do
    acting_as(:unattended) { tasks(:cardapio).close(how: "concluída pelo cartão", evidence: evidences(:forno_conferido), **AGENT) }

    assert_equal [ "aceita", "system" ], [ @close_cardapio.reload.status, @close_cardapio.events.order(:id).last.presence ]
  end

  test "settles the duplicate kinds by what happened to the duplicate and to the one that stays" do
    dropped, closed, kept_closed = acting_as(:agent) do
      [ Proposal.propose(kind: "descartar-acao", summary: "a", target: "TASK-0903", into: "TASK-0904", **AGENT),
        Proposal.propose(kind: "unificar-acao", summary: "b", target: "TASK-0905", into: "TASK-0904", **AGENT),
        Proposal.propose(kind: "descartar-acao", summary: "c", target: "TASK-0901", into: "TASK-0908", **AGENT) ]
    end

    acting_as(:owner) do
      tasks(:orcamento_forno).drop(reason: "duplicada", duplicate_of: "TASK-0904")
      tasks(:centeio).close(how: "testado")
      tasks(:cardapio).close(how: "fechado")
    end

    assert_equal [ "aceita", "TASK-0903 já está descartada" ], [ dropped.reload.status, dropped.reason ]
    assert_equal [ "rejeitada", "TASK-0905 já está fechada" ], [ closed.reload.status, closed.reason ]
    assert_equal [ "rejeitada", "TASK-0908 (a que ficaria) já está fechada" ], [ kept_closed.reload.status, kept_closed.reason ]
  end

  test "merging the duplicate settles its unificar-acao as accepted" do
    proposal = acting_as(:agent) { Proposal.propose(kind: "unificar-acao", summary: "o mesmo", target: "TASK-0905", into: "TASK-0904", **AGENT) }

    acting_as(:owner) { tasks(:centeio).merge(into: "TASK-0904") }

    assert_equal [ "aceita", "TASK-0905 já está descartada" ], [ proposal.reload.status, proposal.reason ]
  end

  # The review of PR #129: what he had done before he put it back settles it no more.
  test "keeps in the queue a proposal the owner put back there, until he acts again" do
    task = tasks(:forno)
    [ -> { task.suggest_due("2026-12-21", reason: "a lenha chega", **provenance_of(:agent)); task.due_proposals.sole },
      -> { Proposal.propose(kind: "fechar-acao", target: task, summary: "Forno conferido", **provenance_of(:agent)) } ].each_with_index do |open, turn|
      proposal = acting_as(:agent, &open)
      acting_as(:owner) { task.set_due("2026-12-2#{turn + 2}") }
      assert_equal "rejeitada", proposal.reload.status

      acting_as(:owner) { proposal.reopen(reason: "pensando melhor") }
      acting_as(:agent) { task.add_note("nota #{turn}", **provenance_of(:agent)) }
      assert_equal "aberta", proposal.reload.status, proposal.kind

      acting_as(:owner) { task.set_due("2026-12-2#{turn + 5}") }
      assert_equal "rejeitada", proposal.reload.status, proposal.kind
    end
  end

  test "accepting a proposal settles the other proposals its effect made obsolete" do
    other = acting_as(:agent) { Proposal.propose(kind: "atualizar-acao", summary: "Mudar o prazo", target: "TASK-0901", **AGENT) }

    acting_as(:owner) { @close_forno.accept }

    assert_equal [ "aceita", "rejeitada" ], [ @close_forno.reload.status, other.reload.status ]
  end

  test "leaves the kinds the owner's acts do not settle open" do
    acting_as(:owner) { tasks(:forno_novo).close(how: "feito") }

    assert_equal "aberta", proposals(:reestimar_forno_novo).reload.status
  end
end

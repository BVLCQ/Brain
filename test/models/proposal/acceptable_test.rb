require "test_helper"

# Accepting a proposal and batch accept (D-08): test_review_queue.py's accept_batch cases, and the implicit approval of
# test_issue21_implicit_approval.py — the owner confirming in his session is the approval; anyone else needs his words.
class Proposal::AcceptableTest < ActiveSupport::TestCase
  include TaskTestHelper

  AGENT = { prov: "observado", source: "SRC-0001" }.freeze

  def propose(**attributes)
    acting_as(:agent) { Proposal.propose(**AGENT, **attributes) }
  end

  test "accepting fechar-acao closes the task, with the summary as how unless the owner says how" do
    by_summary = propose(kind: "fechar-acao", summary: "Cardápio fechado com a Marina-demo", target: "TASK-0908")
    by_owner = propose(kind: "fechar-acao", summary: "Forno conferido", target: "TASK-0901", evidence: "foto nova")

    acting_as(:owner) do
      by_summary.accept
      by_owner.accept(how: "conferido com o Heitor-demo")
    end

    assert_equal [ "fechada", "Cardápio fechado com a Marina-demo" ], [ tasks(:cardapio).status, tasks(:cardapio).closure.how ]
    assert_equal "conferido com o Heitor-demo", tasks(:forno).closure.how
    assert_equal [ "aceita", Date.new(2026, 12, 14) ], [ by_summary.status, by_summary.closed_on ]
    assert_equal({ "effect" => "Fechar TASK-0908 (Fechar o cardápio de Natal)" }, by_summary.events.find_by(action: "proposal_accepted").particulars)
    assert_equal %w[ proposal_accepted task_closed ], Event.where(action: %w[ proposal_accepted task_closed ]).order(:id).limit(2).pluck(:action)
  end

  test "accepting descartar-acao drops the duplicate, and unificar-acao merges it into the one that stays" do
    drop = propose(kind: "descartar-acao", summary: "Duplicada do forno novo", target: "TASK-0903", into: "TASK-0902")
    merge = propose(kind: "unificar-acao", summary: "O mesmo forno", target: "TASK-0905", into: "TASK-0901")

    acting_as(:owner) do
      drop.accept
      merge.accept
    end

    assert_equal [ "descartada", "Duplicada do forno novo", tasks(:forno_novo) ],
      [ tasks(:orcamento_forno).status, tasks(:orcamento_forno).drop_reason, tasks(:orcamento_forno).duplicate_of ]
    assert tasks(:centeio).merged?
    assert_equal tasks(:forno), tasks(:centeio).duplicate_of
  end

  test "accepting reestimar sets the new effort, and kinds without an effect record the acceptance only" do
    acting_as(:owner) do
      proposals(:reestimar_forno_novo).accept(effort: "2h")
      proposals(:vitrine_no_plano).accept
    end

    assert_equal 120, tasks(:forno_novo).effort_minutes
    assert_equal "aceita", proposals(:vitrine_no_plano).status
    assert_equal %w[ proposal_accepted ], proposals(:vitrine_no_plano).events.pluck(:action)
  end

  test "refuses to accept a proposal no longer open, or one whose task is already closed, recording nothing" do
    closed_task = propose(kind: "fechar-acao", summary: "Farinha comprada", target: "TASK-0906")

    acting_as(:owner) do
      error = assert_raises(Brain::Error::Validation) { closed_task.accept }
      assert_equal "proposal_accepted: TASK-0906 já está fechada", error.message
      assert_raises(Brain::Error::Validation) { proposals(:fechar_forno_rejeitada).accept }
    end

    assert_equal "aberta", closed_task.reload.status
    assert_equal %w[ proposal_opened ], Event.pluck(:action)
  end

  test "rolls the acceptance back when its effect is refused" do
    merge = propose(kind: "unificar-acao", summary: "O mesmo forno", target: "TASK-0905", into: "TASK-0901")
    acting_as(:owner) { tasks(:forno).close(how: "conferido") }

    assert_equal "rejeitada", merge.reload.status, "the sweep settled it when the task that stays closed"
    acting_as(:owner) { merge.reopen(reason: "rever") }

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { merge.accept } }
    assert_equal [ "aberta", "aberta" ], [ merge.reload.status, tasks(:centeio).status ]
    assert_not merge.events.exists?(action: "proposal_accepted")
  end

  # test_issue21_implicit_approval.py: the owner's session is the approval, with no typed quote; a relay records his
  # words; nobody else accepts or rejects.
  test "takes the owner's session as his approval, and a relay with his words" do
    in_session = propose(kind: "outro", summary: "Confirmar a nota da farinha")
    relayed = propose(kind: "outro", summary: "Confirmar a nota do forno")

    acting_as(:owner) { in_session.accept }
    acting_as(:relay) { relayed.reject(reason: "ele disse que não") }

    assert_equal [ "owner", nil, "declarado", "painel" ], in_session.events.order(:id).last.slice(:presence, :quote, :prov, :source).values
    assert_equal [ "agent", "pode registrar", "declarado", "chat" ], relayed.events.order(:id).last.slice(:presence, :quote, :prov, :source).values
  end

  test "sends an agent alone to the owner's gate, and refuses Auto-sync, recording nothing" do
    proposal = proposals(:vitrine_no_plano)

    %i[ agent system ].each do |who|
      error = assert_raises(Brain::Error::GateRequired, who.to_s) { acting_as(who) { proposal.accept(**AGENT) } }
      assert_equal "PROP-0902", error.details[:review_code]
      assert_equal "proposal_accepted: aprovação/gate é do dono, com a fala literal dele", error.message
      assert_raises(Brain::Error::GateRequired, who.to_s) { acting_as(who) { proposal.reject(reason: "não", **AGENT) } }
    end

    error = assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { proposal.accept(**AGENT) } }
    assert_match "proibido no noturno", error.message
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { proposal.reject(reason: "não", **AGENT) } }

    assert_equal "aberta", proposal.reload.status
    assert_empty Event.all
  end

  # test_accept_batch_records_individual_events_and_applies_effects
  test "accepts a batch of proposals one by one, each with its event and its effect" do
    close = propose(kind: "fechar-acao", summary: "Feito pelo Heitor-demo", target: "TASK-0908")
    drop = propose(kind: "descartar-acao", summary: "Duplicada do forno novo", target: "TASK-0903", into: "TASK-0902")

    result = acting_as(:owner) { Proposal.accept_batch([ close.code, " r-1 ", drop.code ]) }

    assert_equal [ close, drop ], result.accepted
    assert_empty result.failed
    assert_equal [ close.code, drop.code ], Event.where(action: "proposal_accepted").order(:id).pluck(:code)
    assert_equal [ "fechada", "descartada" ], [ tasks(:cardapio).status, tasks(:orcamento_forno).status ]
  end

  # test_accept_batch_blocks_ports_and_individual_items
  test "refuses doors and items that need their own decision in a batch, and touches none of them" do
    close = propose(kind: "fechar-acao", summary: "Feito", target: "TASK-0908")
    codes = [ close.code, "PROP-0904", "ASK-0901", "DUPE:a-901:a-902", "FOCUS-0001", "PUB-0001", "FB-0001", "M-1", "S-1", "F-1", "TASK-0901" ]

    result = acting_as(:owner) { Proposal.accept_batch(codes) }

    assert_equal [ close ], result.accepted
    failed = result.failed.to_h { [ it[:code], it[:status] ] }
    # The legacy forms are the same doors: M-1 is MSG-0001, S-1 is PUB-0001 and F-1 is FOCUS-0001, each refused once.
    assert_equal %w[ PROP-0904 FOCUS-0001 PUB-0001 FB-0001 MSG-0001 ], failed.select { |_, status| status == "rejected_door" }.keys
    assert_equal %w[ ASK-0901 DUPE:TASK-0901:TASK-0902 TASK-0901 ], failed.select { |_, status| status == "rejected_kind" }.keys
    assert_equal "portas externas não entram em aceite em lote — aprove individualmente", result.failed.find { it[:code] == "PROP-0904" }[:error]
    assert_equal [ "aberta", "aberta" ], [ proposals(:atalho_publico).status, questions(:empreiteiro).status ]
  end

  # test_accept_batch_is_resilient_per_item
  test "keeps accepting the rest of a batch when one item is refused" do
    first = propose(kind: "fechar-acao", summary: "Feito 1", target: "TASK-0908")
    closed = propose(kind: "fechar-acao", summary: "Feito 2", target: "TASK-0906")
    last = propose(kind: "fechar-acao", summary: "Feito 3", target: "TASK-0904")

    result = acting_as(:owner) { Proposal.accept_batch([ closed.code, first.code, "PROP-9999", last.code ]) }

    assert_equal [ first, last ], result.accepted
    assert_equal [ [ closed.code, "error" ], [ "PROP-9999", "error" ] ], result.failed.map { [ it[:code], it[:status] ] }
    assert_equal "proposta 'PROP-9999' não existe", result.failed.last[:error]
    assert_equal [ first.code, last.code ], Event.where(action: "proposal_accepted").order(:id).pluck(:code)
    assert_equal "aberta", closed.reload.status
  end

  # test_nightly_refuses_batch_accept_without_recording
  test "refuses a whole batch from Auto-sync or an agent alone, recording nothing" do
    proposal = propose(kind: "fechar-acao", summary: "Feito", target: "TASK-0908")

    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Proposal.accept_batch([ proposal.code ]) } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Proposal.accept_batch([ proposal.code ]) } }
    assert_equal [ "aberta", "fazendo" ], [ proposal.reload.status, tasks(:cardapio).status ]
    assert_equal %w[ proposal_opened ], Event.pluck(:action)
  end

  test "lets a relay accept a batch with the owner's words on every event" do
    proposal = propose(kind: "fechar-acao", summary: "Feito", target: "TASK-0908")

    acting_as(:relay) { Proposal.accept_batch([ proposal.code ]) }

    assert_equal [ "pode registrar" ], Event.where(action: %w[ proposal_accepted task_closed ]).distinct.pluck(:quote)
  end
end

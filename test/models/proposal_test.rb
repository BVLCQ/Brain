require "test_helper"

# Brain 2's `proposal add`, `proposal reject`, its states and schema rules (test_review_core.py, test_review_queue.py),
# and the rule that a rejected proposal comes back only with new evidence (spec/07 §3).
class ProposalTest < ActiveSupport::TestCase
  include TaskTestHelper, UndoVoice

  AGENT = { prov: "observado", source: "SRC-0001" }.freeze

  def propose(**attributes)
    acting_as(:agent) { Proposal.propose(**AGENT, **attributes) }
  end

  # proposal.opened (R01-40): the code comes from the sequence, never the caller.
  test "opens a proposal with the next code, its target and evidence, and records it" do
    proposal = propose(kind: "fechar-acao", summary: "Forno conferido pelo Heitor-demo", target: "A-0908",
      evidence: "Heitor-demo mandou a foto do forno aceso")

    assert_equal [ "PROP-0001", "aberta", tasks(:cardapio) ], [ proposal.code, proposal.status, proposal.target ]
    assert_equal [ "observado", "SRC-0001", Date.new(2026, 12, 14) ], [ proposal.prov, proposal.source, proposal.proposed_on ]

    event = proposal.events.sole
    assert_equal "proposal_opened", event.action
    assert_equal({ "kind" => "fechar-acao", "summary" => "Forno conferido pelo Heitor-demo", "target" => "TASK-0908",
      "evidence" => "Heitor-demo mandou a foto do forno aceso" }, event.particulars["after"])
  end

  test "keeps a target that is not a task as its code, in the current form" do
    plan = propose(kind: "mudar-plano", summary: "Separar a vitrine da reforma", target: "P1")
    other = propose(kind: "outro", summary: "Confirmar a nota", target: "TASK-0904")

    assert_equal [ nil, "PROJ-1" ], [ plan.target, plan.target_code ]
    assert_equal [ tasks(:das), nil ], [ other.target, other.target_code ]
    assert_equal "Mudar plano: Separar a vitrine da reforma", plan.effect
  end

  # test_review_core.py::OwnerGateTests::test_approvals_need_owner: an agent proposal is a fact with a source.
  test "refuses an agent's proposal without provenance or source, and keeps no code" do
    acting_as(:agent) do
      assert_raises(Brain::Error::Validation) { Proposal.propose(kind: "outro", summary: "s") }
      error = assert_raises(Brain::Error::Validation) { Proposal.propose(kind: "outro", summary: "s", prov: "observado") }
      assert_equal "source", error.details[:field]
    end

    assert_equal "PROP-0001", propose(kind: "outro", summary: "s").code
  end

  test "refuses a kind Brain 2 does not have, and a summary left blank" do
    error = assert_raises(Brain::Error::Validation) { propose(kind: "perfil", summary: "Trocar o cargo") }
    assert_equal "proposal_opened: kind de proposta inválido: 'perfil'", error.message

    [ nil, "", " \u2028" ].each do |summary|
      assert_raises(ActiveRecord::RecordInvalid, summary.inspect) { propose(kind: "outro", summary:) }
    end
    assert_empty Event.all
  end

  test "carries the public text of a framework proposal, and only of one" do
    error = assert_raises(Brain::Error::Validation) { propose(kind: "framework", summary: "Atalho", issue_title: "Atalho") }
    assert_equal "issue_body", error.details[:field]
    assert_raises(Brain::Error::Validation) { propose(kind: "outro", summary: "Atalho", issue_title: "Atalho") }

    proposal = propose(kind: "framework", summary: "Atalho", issue_title: "Atalho novo", issue_body: "Duplicar com uma tecla.")
    assert proposal.door?
    assert_equal "Abrir issue pública: Atalho novo\nDuplicar com uma tecla.", proposal.effect
  end

  test "refuses a task kind aimed at something that is not a task, and a task nobody has" do
    error = assert_raises(Brain::Error::Validation) { propose(kind: "fechar-acao", summary: "Fechar", target: "PROJ-1") }
    assert_equal "proposal_opened: fechar-acao: o alvo 'PROJ-1' não é uma tarefa (TASK-…)", error.message
    assert_raises(ActiveRecord::RecordNotFound) { propose(kind: "fechar-acao", summary: "Fechar", target: "TASK-0999") }
    assert_raises(Brain::Error::Validation) { propose(kind: "fechar-acao", summary: "Fechar", target: "TASK-0901", into: "TASK-0902") }
  end

  # schema.py: descartar-acao and unificar-acao name two open tasks, and one open proposal per pair.
  test "names two different open tasks in a duplicate proposal, once per pair" do
    proposal = propose(kind: "unificar-acao", summary: "É o mesmo forno", target: "TASK-0902", into: "TASK-0901")
    assert_equal [ tasks(:forno_novo), tasks(:forno) ], [ proposal.target, proposal.into ]
    assert_equal "Unificar TASK-0902 (Encomendar o forno novo) em TASK-0901", proposal.effect

    # No task that stays, the same task twice, and a closed one.
    [ [ "TASK-0901", nil ], [ "TASK-0901", "TASK-0901" ], [ "TASK-0901", "TASK-0906" ] ].each do |target, into|
      assert_raises(Brain::Error::Validation, [ target, into ].inspect) { propose(kind: "descartar-acao", summary: "x", target:, into:) }
    end

    error = assert_raises(Brain::Error::Validation) { propose(kind: "descartar-acao", summary: "x", target: "TASK-0901", into: "TASK-0902") }
    assert_equal "proposal_opened: descartar-acao: já há proposta aberta sobre TASK-0901/TASK-0902 (PROP-0001)", error.message
  end

  test "counts a duplicate proposal of any status as a judged pair" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    assert_includes DuplicatePair.unjudged.map { [ it.task.code, it.other.code ] }, %w[ TASK-0001 TASK-0901 ]

    proposal = propose(kind: "descartar-acao", summary: "Limpar é conferir", target: "TASK-0001", into: "TASK-0901")
    acting_as(:owner) { proposal.reject(reason: "não é a mesma coisa") }

    assert_not_includes DuplicatePair.unjudged.map { [ it.task.code, it.other.code ] }, %w[ TASK-0001 TASK-0901 ]
  end

  test "refuses to propose again what the owner rejected, until there is new evidence" do
    rejected = proposals(:fechar_forno_rejeitada)

    error = assert_raises(Brain::Error::Validation) do
      propose(kind: "fechar-acao", summary: "Forno pronto", target: "TASK-0901", evidence: " heitor-demo  disse que acendeu o forno no SÁBADO ")
    end
    assert_equal "proposal_opened: PROP-0903 já foi rejeitada (ainda falta conferir a chaminé) — só proponha de novo com evidência nova; a mesma, de outra fonte ou escrita de outro jeito, não conta",
      error.message
    assert_equal "evidence", error.details[:field]

    with_new_text = propose(kind: "fechar-acao", summary: "Forno pronto", target: "TASK-0901", evidence: "Caio-demo conferiu a chaminé")
    acting_as(:owner) { with_new_text.reject(reason: "a chaminé ainda não foi trocada") }
    [ { evidence: "#{rejected.evidence}." }, { evidence: rejected.evidence.upcase, source: "SRC-0002" }, { evidence: with_new_text.evidence, summary: "Outro resumo" },
      { summary: rejected.summary } ].each do |given|
      assert_raises(Brain::Error::Validation, given.inspect) { propose(kind: "fechar-acao", target: "TASK-0901", **{ summary: "Forno pronto" }.merge(given)) }
    end
    assert propose(kind: "atualizar-acao", summary: "Forno pronto", target: "TASK-0901", evidence: rejected.evidence).pending?
  end

  test "takes an update for the one its summary names, waiting or rejected" do
    ask = ->(summary, evidence) { acting_as(:agent) { Proposal.ask(kind: "atualizar-acao", target: "TASK-0902", summary:, evidence:, **AGENT) } }
    title, = ask.("Trocar o título", "o cartão")
    owner, how = ask.("Passar para a Sônia-demo", "o cartão")
    assert_equal [ :proposed, "o cartão" ], [ how, title.reload.evidence ]
    assert_equal [ title, :added ], ask.("trocar o TÍTULO.", "a ata")

    acting_as(:owner) { title.reload.reject(reason: "o título fica"); owner.reject(reason: "ainda não") }
    assert_raises(Brain::Error::Validation) { ask.("Trocar o título", "a ata") }
    assert_equal :proposed, ask.("Mudar o esforço", "a ata").last
  end

  test "lets an agent ask again what the system closed, and say again what an undo took back" do
    ask = ->(evidence) { acting_as(:agent) { Proposal.ask(kind: "atualizar-acao", target: "TASK-0902", summary: "Passar para a Sônia-demo", evidence:, **AGENT) } }
    proposal, = ask.("o cartão")
    ask.("a ata")
    acting_as(:unattended) { proposal.events.order(:id).last.undo(**AGENT) }
    assert_equal [ "o cartão", :added ], [ proposal.reload.evidence, ask.("a ata").last ]
    assert_equal "o cartão · a ata", proposal.reload.evidence

    acting_as(:system) { tasks(:forno_novo).close(how: "feito") }
    assert_predicate proposal.reload, :rejected?
    acting_as(:owner) { tasks(:forno_novo).reload.reopen(reason: "falta") }
    assert_equal :proposed, ask.("o cartão").last
  end

  test "compares a rejected proposal with no target by its summary, whatever the evidence" do
    rejected = propose(kind: "outro", summary: "Trocar a lenha de fornecedor")
    acting_as(:owner) { rejected.reject(reason: "não") }

    # The same words, with nothing new to go on them, do not come back; with new evidence they are a new reason.
    assert_raises(Brain::Error::Validation) { propose(kind: "outro", summary: "trocar a LENHA de fornecedor.") }
    assert propose(kind: "outro", summary: "trocar a LENHA de fornecedor.", evidence: "outro coisa").pending?
    assert propose(kind: "outro", summary: "Comprar um forno novo", evidence: nil).pending?
  end

  test "compares a rejected proposal with no target by its summary" do
    first = propose(kind: "outro", summary: "Trocar o fornecedor de farinha")
    acting_as(:owner) { first.reject(reason: "o atual é bom") }

    assert_raises(Brain::Error::Validation) { propose(kind: "outro", summary: "trocar o  fornecedor de FARINHA") }
    assert propose(kind: "outro", summary: "Trocar o fornecedor de manteiga").pending?
  end

  # `proposal reject <id> --quote ""` (cli.py:436-455): the reason is required.
  test "rejects with a reason, and refuses a blank one or a proposal no longer open" do
    proposal = proposals(:vitrine_no_plano)

    acting_as(:owner) do
      [ nil, "", " \u2029" ].each do |reason|
        error = assert_raises(Brain::Error::Validation, reason.inspect) { proposal.reject(reason:) }
        assert_equal "proposal_rejected: PROP-0902: motivo vazio — informe o motivo", error.message
      end

      proposal.reject(reason: "a vitrine é outra obra")
      assert_equal [ "rejeitada", "a vitrine é outra obra", Date.new(2026, 12, 14) ], [ proposal.status, proposal.reason, proposal.closed_on ]
      assert_equal({ "reason" => "a vitrine é outra obra" }, proposal.events.sole.particulars)

      error = assert_raises(Brain::Error::Validation) { proposal.reject(reason: "de novo") }
      assert_equal "proposal_rejected: proposta PROP-0902 não está aberta (rejeitada)", error.message
    end
  end

  test "expires an open proposal with a reason, as obsoleta" do
    proposal = proposals(:vitrine_no_plano)

    acting_as(:agent) do
      assert_raises(Brain::Error::Validation) { proposal.expire(reason: " ", prov: "observado") }
      proposal.expire(reason: "a reforma foi adiada", prov: "observado")
      assert_raises(Brain::Error::Validation) { proposal.expire(reason: "de novo", prov: "observado") }
    end

    assert_equal [ "obsoleta", "a reforma foi adiada" ], [ proposal.status, proposal.reason ]
    assert_equal "proposal_expired", proposal.events.sole.action
  end

  test "reopens a rejected or expired proposal with a reason, back to the queue" do
    proposal = proposals(:fechar_forno_rejeitada)

    acting_as(:owner) do
      assert_raises(Brain::Error::Validation) { proposal.reopen(reason: "") }
      proposal.reopen(reason: "a chaminé foi conferida")
      assert_raises(Brain::Error::Validation) { proposal.reopen(reason: "de novo") }
    end

    assert_equal [ "aberta", nil, nil ], [ proposal.status, proposal.reason, proposal.closed_on ]
    assert_equal({ "reason" => "a chaminé foi conferida", "before" => { "status" => "rejeitada", "reason" => "ainda falta conferir a chaminé" } },
      proposal.events.sole.particulars)
  end

  # #55's sweep: reopening is the owner's, so taking it back is his, though expiring by name is anyone's.
  test "refuses an agent alone and an unattended run the undo of the owner's reopening, whatever it reopened" do
    { vitrine_no_plano: :expire, fechar_forno_rejeitada: nil }.each do |fixture, settle|
      proposal = proposals(fixture)
      acting_as(:agent) { proposal.public_send(settle, reason: "a reforma foi adiada", prov: "observado") } if settle
      acting_as(:owner) { proposal.reopen(reason: "voltou") }

      assert_owner_undoes_alone proposal
    end
  end

  test "reopens a proposal the sweep settled, never one the owner accepted" do
    swept = propose(kind: "fechar-acao", summary: "Farinha comprada", target: "TASK-0906")
    Proposal.sweep

    acting_as(:owner) do
      proposals(:vitrine_no_plano).accept
      error = assert_raises(Brain::Error::Validation) { proposals(:vitrine_no_plano).reopen(reason: "mudei de ideia") }
      assert_equal "proposal_reopened: proposta PROP-0902 foi aceita pelo dono — desfaça o efeito na própria tarefa", error.message

      swept.reload.reopen(reason: "a compra não chegou")
    end
    assert_equal "aberta", swept.status
  end

  test "reopens a duplicate proposal only while its pair has no other open one" do
    first = propose(kind: "descartar-acao", summary: "Mesmo forno", target: "TASK-0902", into: "TASK-0901")
    acting_as(:owner) { first.reject(reason: "não é") }
    propose(kind: "unificar-acao", summary: "Mesmo forno, agora com a nota", target: "TASK-0901", into: "TASK-0902", evidence: "nota nova")

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { first.reopen(reason: "era sim") } }
    assert_equal "proposal_reopened: descartar-acao: já há proposta aberta sobre TASK-0902/TASK-0901 (PROP-0002)", error.message
  end

  test "keeps a summary with unicode separators as given" do
    proposal = propose(kind: "outro", summary: "Forno\u2028misto\u0085e lenha\u2029ok")

    assert_equal "Forno\u2028misto\u0085e lenha\u2029ok", proposal.reload.summary
  end

  test "finds a proposal by any form of its code" do
    assert_equal proposals(:vitrine_no_plano), Proposal.find_by_code!("r-902")
    assert_equal "PROP-0902", proposals(:vitrine_no_plano).to_param
  end

  test "refuses one task as both the duplicate and the one that stays in the database too" do
    assert_raises(ActiveRecord::StatementInvalid) do
      Proposal.new(code: "PROP-0950", kind: "descartar-acao", summary: "x", target: tasks(:forno), into: tasks(:forno),
        proposed_on: Date.new(2026, 12, 14)).save!(validate: false)
    end
  end
end

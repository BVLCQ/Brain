require "test_helper"

# The `opportunities` extension (K-02, N-02; Brain 2's `opportunity` commands, schema._validate_portfolio and
# state.Opportunity): the status machine, ICE suggested then confirmed, the declared gain and the process link that
# `enhances: processes` brings.
class Opportunities::OpportunityTest < ActiveSupport::TestCase
  include TaskTestHelper, UndoVoice

  test "adds an opportunity in ideia, numbered and recorded with its provenance" do
    opportunity = acting_as(:owner) do
      Opportunities::Opportunity.add(title: "Vender pão de fermentação natural por assinatura", area: "Produção",
        kind: "novo-processo", problem: "clientes pedem toda semana", people: [ "Mari-demo", "eu" ], goal: "G92")
    end

    assert_equal [ "OPP-0001", "ideia", "producao", "GOAL-92" ], [ opportunity.code, opportunity.status, opportunity.area_slug, opportunity.goal_code ]
    assert_equal %w[ marina-demo voce ], opportunity.people
    assert_equal [ "declarado", "painel" ], [ opportunity.prov, opportunity.source ]
    assert_equal [ "opportunity_added", "OPP-0001" ], [ opportunity.events.sole.action, opportunity.events.sole.code ]
    assert_equal "ideia", opportunity.events.sole.particulars.dig("after", "status")
  end

  test "keeps melhoria-de-processo as the kind when none is given, and refuses a kind it does not know" do
    opportunity = acting_as(:owner) { Opportunities::Opportunity.add(title: "Etiquetas na vitrine", area: "atendimento") }

    assert_equal "melhoria-de-processo", opportunity.kind
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Opportunities::Opportunity.add(title: "Outra", area: "atendimento", kind: "grande") } }
  end

  # schema._validate_portfolio: "agente só cria oportunidade em status 'ideia'".
  test "lets an agent or an unattended run create only in ideia, and the owner's voice in any status but em-andamento" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { add_in("triagem", **provenance_of(:agent)) } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { add_in("priorizada", **provenance_of(:unattended)) } }

    assert_equal "ideia", acting_as(:agent) { add_in("ideia", **provenance_of(:agent)) }.status
    assert_equal "ideia", acting_as(:unattended) { add_in("ideia", **provenance_of(:unattended)) }.status
    assert_equal "triagem", acting_as(:relay) { add_in("triagem") }.status
    assert_equal "priorizada", acting_as(:owner) { add_in("priorizada") }.status
  end

  test "takes presence from Current, never from an argument" do
    assert_raises(ArgumentError) do
      acting_as(:agent) { Opportunities::Opportunity.add(title: "Forno novo", area: "producao", status: "triagem", by: "owner", **provenance_of(:agent)) }
    end
  end

  test "makes an agent name the source of an opportunity it records" do
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { add_in("ideia", prov: "observado") } }
  end

  test "reaches em-andamento only through promotion, even for the owner" do
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { add_in("em-andamento") } }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunities_opportunities(:encomendas).change_status("em-andamento") } }
    assert_match "promo", error.message
    assert_equal "triagem", opportunities_opportunities(:encomendas).reload.status
  end

  test "moves an opportunity through the stages, each change recorded with before and after" do
    opportunity = opportunities_opportunities(:encomendas)

    acting_as(:owner) { opportunity.change_status("priorizada") }

    assert_equal "priorizada", opportunity.status
    event = opportunity.events.sole
    assert_equal [ "opportunity_status_changed", "triagem", "priorizada" ], [ event.action, event.particulars["before"], event.particulars["after"] ]
  end

  test "needs a reason for the laterals, em-espera and descartada" do
    opportunity = opportunities_opportunities(:encomendas)

    %w[ em-espera descartada ].each do |status|
      assert_raises(Brain::Error::Validation, status) { acting_as(:owner) { opportunity.change_status(status) } }
      assert_raises(Brain::Error::Validation, status) { acting_as(:owner) { opportunity.change_status(status, reason: " \u2028 ") } }
    end

    acting_as(:owner) { opportunity.change_status("em-espera", reason: "depois do Natal") }
    assert_equal [ "em-espera", "depois do Natal" ], [ opportunity.status, opportunity.events.sole.particulars["reason"] ]
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { add_in("descartada") } }
  end

  test "leaves every move of an opportunity to the owner, back to ideia included" do
    opportunity = opportunities_opportunities(:encomendas)

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { opportunity.change_status("priorizada") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { opportunity.change_status("descartada", reason: "repetida") } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { opportunity.change_status("ideia", **provenance_of(:agent)) } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { opportunity.change_status("ideia", **provenance_of(:unattended)) } }
    assert_equal "triagem", opportunity.reload.status

    acting_as(:relay) { opportunity.change_status("ideia") }
    assert_equal "ideia", opportunity.status
  end

  test "refuses a status it does not know, and records nothing for a move to where it already is" do
    opportunity = opportunities_opportunities(:encomendas)

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.change_status("pronta") } }
    assert_no_difference -> { Event.count } do
      acting_as(:owner) { opportunity.change_status("triagem") }
    end
  end

  test "computes the ICE score from impact, confidence and ease, and none while one is missing" do
    assert_equal 60, opportunities_opportunities(:levain_automatico).score
    assert_nil opportunities_opportunities(:encomendas).score
    assert_nil opportunities_opportunities(:levain_automatico).tap { it.ease = nil }.score
  end

  test "keeps an agent's ICE as a suggestion with its reason, and the owner's as confirmed" do
    opportunity = opportunities_opportunities(:encomendas)

    acting_as(:agent) { opportunity.rate(impact: 4, confidence: 2, ease: 3, reason: "três pedidos perdidos em dezembro", **provenance_of(:agent)) }
    assert_equal [ 24, true, "três pedidos perdidos em dezembro" ], [ opportunity.score, opportunity.ice_suggested, opportunity.ice_reason ]

    acting_as(:unattended) { opportunity.rate(impact: 4, confidence: 3, ease: 3, **provenance_of(:unattended)) }
    assert opportunity.ice_suggested

    acting_as(:relay) { opportunity.rate(impact: 5, confidence: 3, ease: 3, reason: "ignorada") }
    assert_equal [ 45, false, nil ], [ opportunity.score, opportunity.ice_suggested, opportunity.ice_reason ]
    assert_equal %w[ opportunity_scored ] * 3, opportunity.events.pluck(:action)
    assert_equal({ "impact" => 5, "confidence" => 3, "ease" => 3, "suggested" => false }, opportunity.events.last.particulars["after"])
  end

  test "confirms a suggested ICE as the owner, with its values" do
    opportunity = opportunities_opportunities(:levain_automatico)

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { opportunity.confirm_ice } }
    acting_as(:owner) { opportunity.confirm_ice }

    assert_equal [ 60, false, nil ], [ opportunity.score, opportunity.ice_suggested, opportunity.ice_reason ]
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunities_opportunities(:encomendas).confirm_ice } }
  end

  test "takes each ICE axis as a whole number from 1 to 5, and points to the rubric otherwise" do
    opportunity = opportunities_opportunities(:encomendas)

    [ 0, 6, 9, -1, 2.5, true, "x", nil ].each do |value|
      error = assert_raises(Brain::Error::Validation, value.inspect) { acting_as(:owner) { opportunity.rate(impact: value, confidence: 3, ease: 3) } }
      assert_match "rubrica", error.message
      assert_equal "impact", error.details[:field]
    end
    acting_as(:owner) { opportunity.rate(impact: "5", confidence: 1, ease: 1) }
    assert_equal 5, opportunity.score
  end

  test "keeps the gain in hours as declared, and never estimates it from the process" do
    opportunity = opportunities_opportunities(:levain_automatico)
    acting_as(:owner) { extensions(:processes).turn_on }

    assert_equal 21.0, opportunity.linked_process["hours_per_month"]
    assert_nil opportunity.hours_saved

    acting_as(:owner) { opportunity.revise(hours_saved: 12.5) }
    assert_equal 12.5, opportunity.hours_saved
    assert_equal({ "hours_saved" => nil }, opportunity.events.sole.particulars["before"])
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.revise(hours_saved: -1) } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.revise(hours_saved: "muitas") } }
  end

  test "renames an opportunity with its own event, so what follows the title hears it" do
    opportunity = opportunities_opportunities(:encomendas)

    acting_as(:owner) { opportunity.rename("Encomendas de Natal pelo site") }

    event = opportunity.events.sole
    assert_equal [ "opportunity_renamed", "Encomendas de Natal por mensagem", "Encomendas de Natal pelo site" ],
      [ event.action, event.particulars["before"], event.particulars["after"] ]
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.rename("") } }
    assert_no_difference(-> { Event.count }) { acting_as(:owner) { opportunity.rename("Encomendas de Natal pelo site") } }
  end

  test "revises what the owner or an agent may change, and leaves the plan nodes to the promotion" do
    opportunity = opportunities_opportunities(:encomendas)

    error = assert_raises(Brain::Error::Ambiguous) { acting_as(:owner) { opportunity.revise(people: [ "Chef-demo" ]) } }
    assert_equal %w[ heitor-demo marina-demo ], error.details[:candidates].sort

    acting_as(:agent) { opportunity.revise(problem: "o caderno do balcão some", people: [ "heitor-demo" ], **provenance_of(:agent)) }
    assert_equal [ "o caderno do balcão some", [ "heitor-demo" ] ], [ opportunity.problem, opportunity.people ]
    assert_raises(ArgumentError) { acting_as(:owner) { opportunity.revise(project: "PROJ-91") } }
    assert_raises(ArgumentError) { acting_as(:owner) { opportunity.revise(status: "piloto") } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.revise(goal: "GOAL-9") } }
  end

  test "links a process only while the processes extension is on" do
    opportunity = opportunities_opportunities(:encomendas)
    acting_as(:owner) { extensions(:processes).turn_off }

    assert_nil opportunities_opportunities(:levain_automatico).linked_process, "the link is kept, and hidden while processes is off"
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.revise(process: "PROC-0092") } }

    acting_as(:owner) { extensions(:processes).turn_on }
    acting_as(:owner) { opportunity.revise(process: "proc-92") }

    assert_equal "PROC-0092", opportunity.process_code
    assert_equal({ "code" => "PROC-0092", "title" => "Fechar o caixa", "area_slug" => "financeiro", "status" => "ativo", "hours_per_month" => 6.0 },
      opportunity.linked_process)
    assert opportunity.linked_process.frozen?
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.revise(process: "PROC-0404") } }

    acting_as(:owner) { extensions(:processes).turn_off }
    assert_nil opportunity.linked_process
    assert_equal "PROC-0092", opportunity.reload.process_code
  end

  test "adds each new source of evidence once, counting every time it was seen" do
    opportunity = opportunities_opportunities(:levain_automatico)

    acting_as(:agent) { opportunity.add_evidence(prov: "observado", source: "SRC-0002") }
    acting_as(:owner) { opportunity.add_evidence(source: "SRC-0001") }

    assert_equal [ %w[ SRC-0001 SRC-0002 ], 3 ], [ opportunity.evidence, opportunity.evidence_count ]
    assert_equal %w[ opportunity_evidenced ] * 2, opportunity.events.pluck(:action)
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.add_evidence(source: " ") } }
  end

  # The undo registry (ADR-0003, E-11): each verb's inverse, as the catalog declares the commands'. The toast's
  # Desfazer runs the same inverses; an agent alone answers to the inverse's own class (an owner act is `gate_required`).
  test "undoes an added opportunity out of the flow to descartada, and the redo brings it back to ideia" do
    opportunity = acting_as(:owner) { Opportunities::Opportunity.add(title: "Fila do balcão no app", area: "atendimento") }
    event = opportunity.events.sole

    acting_as(:owner) { event.undo }

    assert_equal "descartada", opportunity.reload.status
    undo = opportunity.events.order(:id).last
    assert_equal [ "opportunity_status_changed", "ideia", "descartada", event.id ],
      [ undo.action, undo.particulars["before"], undo.particulars["after"], undo.undoes_event_id ]
    assert_match(/desfeito/, undo.particulars["reason"])

    acting_as(:owner) { undo.reload.undo }

    assert_equal "ideia", opportunity.reload.status
    assert_equal "opportunity_status_changed", opportunity.events.order(:id).last.action
  end

  test "refuses an agent alone the undo of an added opportunity, whose inverse is an owner act" do
    opportunity = acting_as(:owner) { Opportunities::Opportunity.add(title: "Fila do balcão no app", area: "atendimento") }

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { opportunity.events.sole.undo } }
    assert_equal "ideia", opportunity.reload.status
  end

  test "undoes a revision back to the state its event recorded, and nothing more" do
    opportunity = opportunities_opportunities(:encomendas)
    acting_as(:owner) { opportunity.revise(problem: "pedidos por mensagem também", hours_saved: 12.5) }
    event = opportunity.events.order(:id).last

    acting_as(:owner) { event.undo }

    assert_equal [ "as encomendas de Natal chegam por telefone e se perdem no caderno do balcão", nil ],
      [ opportunity.reload.problem, opportunity.hours_saved ]
    undo = opportunity.events.order(:id).last
    assert_equal [ { "problem" => "pedidos por mensagem também", "hours_saved" => 12.5 },
      { "problem" => opportunity.problem, "hours_saved" => nil } ], [ undo.particulars["before"], undo.particulars["after"] ]
  end

  test "undoes a rename, a move and a rating to the state its event recorded" do
    opportunity = opportunities_opportunities(:encomendas)

    acting_as(:owner) { opportunity.rename("Encomendas de Natal pelo site") }
    acting_as(:owner) { opportunity.events.order(:id).last.undo }
    assert_equal "Encomendas de Natal por mensagem", opportunity.reload.title

    acting_as(:owner) { opportunity.change_status("priorizada") }
    acting_as(:owner) { opportunity.events.order(:id).last.undo }
    assert_equal "triagem", opportunity.reload.status

    acting_as(:owner) { opportunity.rate(impact: 4, confidence: 3, ease: 5) }
    acting_as(:owner) { opportunity.events.order(:id).last.undo }
    assert_equal [ nil, nil, nil, nil ], [ opportunity.reload.impact, opportunity.confidence, opportunity.ease, opportunity.score ]
  end

  test "undoes the owner's confirm back to the suggestion it took, with the agent's reason" do
    opportunity = opportunities_opportunities(:levain_automatico)
    reason = opportunity.ice_reason

    acting_as(:owner) { opportunity.confirm_ice }
    assert_not opportunity.ice_suggested

    acting_as(:owner) { opportunity.events.order(:id).last.undo }

    assert_equal [ 60, true, reason ], [ opportunity.reload.score, opportunity.ice_suggested, opportunity.ice_reason ]
  end

  # #55: the owner's word on an ICE, taken away or brought back, needs his voice whichever side of the change holds it.
  # name => [ the fixture, the owner's acts; the last event is the one undone ]
  CONFIRMED_ICE = {
    "the owner's confirmation" => [ :levain_automatico, [ ->(it) { it.confirm_ice } ] ],
    "the owner's own rating" => [ :encomendas, [ ->(it) { it.rate(impact: 1, confidence: 1, ease: 1) } ] ],
    "the owner's undo of his confirmation" => [ :levain_automatico, [ ->(it) { it.confirm_ice }, ->(it) { it.events.last.undo } ] ],
    "the owner's undo of his own rating" => [ :encomendas, [ ->(it) { it.rate(impact: 5, confidence: 5, ease: 5) }, ->(it) { it.events.last.undo } ] ]
  }.freeze

  CONFIRMED_ICE.each do |name, (fixture, acts)|
    test "refuses an agent alone and an unattended run the undo of #{name}, and lets the owner and his relay both ways" do
      opportunity = opportunities_opportunities(fixture)
      acts.each { |act| acting_as(:owner) { act.call(opportunity.reload) } }

      assert_owner_undoes_alone opportunity
    end
  end

  test "lets an agent alone and an unattended run undo a suggestion that replaced none, or another suggestion" do
    opportunity = opportunities_opportunities(:encomendas)
    first = acting_as(:agent) { suggest_ice(opportunity, ease: 3) }
    second = acting_as(:agent) { suggest_ice(opportunity, ease: 2) }

    acting_as(:agent) { second.undo(**provenance_of(:agent)) }
    assert_equal [ 24, true ], [ opportunity.reload.score, opportunity.ice_suggested ]
    acting_as(:unattended) { first.undo(**provenance_of(:unattended)) }
    assert_equal [ nil, false ], [ opportunity.reload.score, opportunity.ice_suggested ]
  end

  # Taking the suggestion back would leave the ICE confirmed, with nobody confirming it.
  test "refuses an agent the undo of its own suggestion when a confirmed ICE would come back" do
    opportunity = opportunities_opportunities(:encomendas)
    acting_as(:owner) { opportunity.rate(impact: 5, confidence: 3, ease: 3) }
    confirmed = opportunity.events.last

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { suggest_ice(opportunity, ease: 1) } }
    assert_equal [ 45, false ], [ opportunity.reload.score, opportunity.ice_suggested ], "his score stands (D-11)"

    # As one was recorded before #70, over his.
    opportunity.update_columns(ease: 1, ice_suggested: true)
    after = confirmed.particulars["after"]
    assert_refuses_undo opportunity, Event.create!(confirmed.attributes.except("id").merge("presence" => "agent",
      "particulars" => { "before" => after, "after" => { **after, "ease" => 1, "suggested" => true }, "voice" => "agent" }))
    assert opportunity.reload.ice_suggested
  end

  # #55's sweep: a stage past ideia is the owner's, so taking his move back to ideia is not an agent's undo.
  {
    "his move out of ideia" => [ ->(it) { it.change_status("triagem") } ],
    "his dropping of an idea" => [ ->(it) { it.change_status("descartada", reason: "repetida") } ],
    "his undo of an idea added" => [ ->(it) { it.events.last.undo } ],
    "his undo of a move out of ideia" => [ ->(it) { it.change_status("triagem") }, ->(it) { it.events.last.undo } ]
  }.each do |name, acts|
    test "refuses an agent alone and an unattended run the undo of the owner's stages: #{name}" do
      opportunity = acting_as(:agent) { add_in("ideia", **provenance_of(:agent)) }
      acts.each { |act| acting_as(:owner) { act.call(opportunity.reload) } }

      assert_owner_undoes_alone opportunity
    end
  end

  test "refuses the undo of an evidenced source and of a promotion, each with its reason in words" do
    opportunity = opportunities_opportunities(:levain_automatico)
    acting_as(:owner) { extensions(:opportunities).turn_on }
    acting_as(:owner) { opportunity.add_evidence(source: "SRC-0002") }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.events.find_by(action: "opportunity_evidenced").undo } }
    assert_match(/acumula/, error.message)

    acting_as(:owner) { opportunities_opportunities(:encomendas).promote(goal: "GOAL-91") }
    promoted = opportunities_opportunities(:encomendas).events.find_by(action: "opportunity_promoted")
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { promoted.undo } }
    assert_match(/plano/, error.message)
  end

  private
    def add_in(status, **provenance)
      Opportunities::Opportunity.add(title: "Forno novo #{status}", area: "producao", status:, reason: nil, **provenance)
    end

    def suggest_ice(opportunity, ease:)
      opportunity.rate(impact: 4, confidence: 2, ease:, reason: "três pedidos perdidos em dezembro", **provenance_of(:agent))
    end
end

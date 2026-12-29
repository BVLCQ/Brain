require "test_helper"

# What an official extension reaches of the Core through the public API (N-02, spec/11 §5.1): whether an extension is
# on, another extension's record as its exports show it, areas and people by any name, and the planning tree, which it
# grows only behind the Core's structural gate (P1-14).
class Brain::Extensions::CoreAccessTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "says whether an extension is on" do
    assert_not Brain::Extensions.on?("processes")
    acting_as(:owner) { extensions(:processes).turn_on }
    assert Brain::Extensions.on?(:processes)
    assert_not Brain::Extensions.on?("loaves")
  end

  test "finds another extension's record by any form of its code, showing only the fields its manifest exports" do
    acting_as(:owner) { extensions(:processes).turn_on }

    record = Brain::Extensions.find_record("proc-91")
    assert_equal({ "code" => "PROC-0091", "title" => "Alimentar o levain", "area_slug" => "producao", "status" => "ativo", "hours_per_month" => 21.0 },
      record)
    assert record.frozen?
    assert_nil Brain::Extensions.find_record("PROC-0404")
    assert_nil Brain::Extensions.find_record("TASK-0901"), "a Core record is not an extension's"
    assert_nil Brain::Extensions.find_record("não é código")
  end

  test "finds many records at once, each under its code in the current form, in as many queries as one" do
    acting_as(:owner) { extensions(:processes).turn_on }

    found = Brain::Extensions.find_records([ "proc-92", "PROC-0091", "PROC-0404", "TASK-0901", "não é código", nil ])
    assert_equal %w[ PROC-0091 PROC-0092 ], found.keys.sort
    assert_equal Brain::Extensions.find_record("PROC-0092"), found["PROC-0092"]
    assert_empty Brain::Extensions.find_records([])
  end

  test "tells the history of many records at once, the oldest first, in the events their manifest exports and no other" do
    acting_as(:owner) do
      extensions(:opportunities).turn_on
      Opportunities::Opportunity.find_by!(code: "OPP-0091").then { it.rename("Encomendas") && it.change_status("priorizada") }
    end
    Event.create!(action: "opportunity_whispered", eventable: Opportunities::Opportunity.find_by!(code: "OPP-0091"), occurred_on: Current.today, presence: "owner", actor_kind: "owner")

    told = Brain::Extensions.histories([ "opp-91", "OPP-0092", "OPP-0404", "TASK-0901", nil ])
    assert_equal({ "OPP-0091" => %w[ opportunity_renamed opportunity_status_changed ], "OPP-0092" => [] }, told.transform_values { |events| events.map(&:action) })
    assert_equal({ "before" => "Encomendas de Natal por mensagem", "after" => "Encomendas" }, told["OPP-0091"].first.particulars)
    assert told["OPP-0091"].first.particulars.frozen?
  end

  test "tells what Brain 2 recorded of a record in the events Brain would have recorded" do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    { "updated" => { "by" => "owner", "data" => { "title" => "Senha", "people_add" => [ "marina-demo" ], "note" => "vale" } }, "status" => { "by" => "owner", "data" => { "status" => "triagem", "reason" => "x" } }, "closed" => { "data" => {} } }.each do |type, v2|
      Event.create!(action: "v2_opportunity_#{type}", eventable: Opportunities::Opportunity.find_by!(code: "OPP-0091"), particulars: { "v2" => v2 }, occurred_on: Current.today, presence: "owner", actor_kind: "import")
    end

    assert_equal [ [ "opportunity_renamed", { "after" => "Senha" } ], [ "opportunity_revised", { "after" => { "people" => [ "marina-demo" ] }, "note" => "vale" } ],
      [ "opportunity_status_changed", { "after" => "triagem", "reason" => "x" } ] ], Brain::Extensions.histories(%w[ OPP-0091 ])["OPP-0091"].map { [ it.action, it.particulars ] }
  end

  test "finds nothing of an extension that is off" do
    assert_empty Brain::Extensions.histories(%w[ OPP-0091 ])
    assert_nil Brain::Extensions.find_record("PROC-0091")
    assert_empty Brain::Extensions.find_records(%w[ PROC-0091 ])
    assert_empty Brain::Extensions.records("processes.process")
  end

  test "lists another extension's records of a type, in code order, showing only the fields its manifest exports" do
    acting_as(:owner) { extensions(:processes).turn_on }
    records = Brain::Extensions.records("processes.process")

    assert_equal [ [ "PROC-0091", 21.0 ], [ "PROC-0092", 6.0 ] ], records.map { it.values_at("code", "hours_per_month") }
    assert_equal %w[ code title area_slug status hours_per_month ], records.first.keys
    assert records.all?(&:frozen?)
    assert_empty Brain::Extensions.records("processes.unknown")
    assert_empty Brain::Extensions.records("loaves.loaf")
  end

  test "lists the owner's areas by slug and name" do
    assert_equal [ [ "atendimento", "Atendimento" ], [ "financeiro", "Financeiro" ], [ "producao", "Produção" ] ],
      Brain::Extensions::Areas.all.map { [ it.slug, it.name ] }.sort
    assert Brain::Extensions::Areas.all.all?(&:frozen?)
  end

  test "resolves areas and people to the slugs an extension keeps" do
    assert_equal "atendimento", Brain::Extensions::Areas.resolve("Balcao")
    assert_equal "voce", Brain::Extensions::People.resolve("EU")
    assert_equal "marina-demo", Brain::Extensions::People.resolve("Mari-demo")
    assert_raises(Brain::Error::NotFound) { Brain::Extensions::Areas.resolve("confeitaria") }
  end

  test "names people by their slugs in one query, leaving out a slug no one holds" do
    names = nil
    assert_equal 1, queries_in { names = Brain::Extensions::People.names([ "marina-demo", "voce", "marina-demo", "ninguem-demo", nil ]) }

    assert_equal({ "marina-demo" => people(:marina_demo).name, "voce" => people(:voce).name }, names)
    assert_equal 0, queries_in { assert_equal({}, Brain::Extensions::People.names([])) }
  end

  test "reads a node of the plan by any form of its code" do
    node = Brain::Extensions::Planning.node("P91.3")

    assert_equal [ "PROJ-91.3", "deliverable", "Forno misto instalado", "GOAL-91", "PROJ-91" ], node.to_h.values_at(:code, :level, :title, :goal, :project)
    assert_equal [ "goal", "GOAL-91", nil ], Brain::Extensions::Planning.node("G91").to_h.values_at(:level, :goal, :project)
    assert_equal "project", Brain::Extensions::Planning.node("PROJ-92").level
    assert_equal %w[ congelado depois nao-iniciado ], %w[ GOAL-93 PROJ-94 PROJ-91.3 ].map { Brain::Extensions::Planning.node(it).status }
    assert_nil Brain::Extensions::Planning.node("GOAL-404")
    assert_nil Brain::Extensions::Planning.node("TASK-0901")
  end

  test "reads many nodes of the plan in one query per level, each under the code as it was asked for" do
    nodes = nil
    assert_equal 3, queries_in { nodes = Brain::Extensions::Planning.nodes([ "G91", "GOAL-92", "PROJ-92", "P91.3", "GOAL-404", "TASK-0901", nil, "" ]) }

    assert_equal [ "G91", "GOAL-92", "PROJ-92", "P91.3" ], nodes.keys
    assert_equal [ "GOAL-91", "goal" ], nodes["G91"].to_h.values_at(:code, :level)
    assert_equal [ "PROJ-91.3", "deliverable", "GOAL-91", "PROJ-91" ], nodes["P91.3"].to_h.values_at(:code, :level, :goal, :project)
    assert_equal Brain::Extensions::Planning.node("PROJ-92"), nodes["PROJ-92"]
    assert_equal 0, queries_in { assert_equal({}, Brain::Extensions::Planning.nodes([])) }
  end

  test "adds a deliverable behind the gate, with its plan change" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Brain::Extensions::Planning.add("deliverable", under: "PROJ-92", title: "Panetone") } }
    assert_empty PlanChange.all

    node = acting_as(:owner) { Brain::Extensions::Planning.add("deliverable", under: "PROJ-92", title: "Panetone", reason: "pedido da Marina-demo") }

    assert_equal [ "PROJ-92.3", "deliverable", "GOAL-91", "PROJ-92" ], node.to_h.values_at(:code, :level, :goal, :project)
    assert_equal "2026-12-14 · PROJ-92.3 entregável criado sob PROJ-92: Panetone · pedido da Marina-demo · evidência: — · aprovado: \"na sessão do dono\"",
      PlanChange.sole.log_line
  end

  test "reads a record's documents through the public read, frozen, and none while its extension is off" do
    acting_as(:owner) do
      extensions(:processes).turn_on
      DocLink.link(target: "PROC-0091", kind: "playbook", ref: "SRC-0901", title: "O manual do forno")
    end

    docs = Brain::Extensions::Docs.of("proc-91")
    assert_equal [ "SRC-0901", "playbook", "playbook", "O manual do forno" ], docs.sole.to_h.values_at(:ref, :kind, :kind_label, :title)
    assert docs.sole.frozen? && docs.frozen?
    assert_nil docs.sole.drive_id

    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "apresentacao", ref: "SRC-0902") }
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: "docs.google.com/document/u/0/d/documento-do-forno-demo/edit") }
    assert_equal "documento-do-forno-demo", Brain::Extensions::Docs.of("PROC-0091").last.drive_id
    assert_equal [ "playbook", "apresentação", "playbook" ], Brain::Extensions::Docs.of("PROC-0091").map(&:kind_label), "the kind comes worded, never the enum's name"

    each = Brain::Extensions::Docs.of_each(%w[ PROC-0091 PROC-0092 PROC-0404 ])
    assert_equal({ "PROC-0091" => Brain::Extensions::Docs.of("PROC-0091"), "PROC-0092" => [] }, each)

    acting_as(:owner) { extensions(:processes).turn_off }
    assert_empty Brain::Extensions::Docs.of("PROC-0091")
    assert_empty Brain::Extensions::Docs.of_each(%w[ PROC-0091 ])
    assert_empty Brain::Extensions::Docs.of("TASK-0901"), "a Core record is no target"
    assert_empty Brain::Extensions::Docs.of("não é código")
  end
end

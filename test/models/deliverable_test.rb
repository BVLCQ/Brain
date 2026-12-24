require "test_helper"

class DeliverableTest < ActiveSupport::TestCase
  include TaskTestHelper

  # test_brain.py::PlanAddTests: a deliverable is numbered in its project's sequence, after the last one, with no gate.
  test "adds a deliverable to a project, numbered in the project's sequence" do
    project = acting_as(:owner) { Goal.add(title: "Outro goal").add_project(title: "Segundo") }
    first, second = acting_as(:agent) do
      [ project.add_deliverable(title: "Algo", due: "2026-12-21", weight: 2, prov: "observado"),
        project.add_deliverable(title: "Terceiro", weight: "1", prov: "observado") ]
    end

    assert_equal [ "PROJ-1.1", "PROJ-1.2" ], [ first.code, second.code ]
    assert_equal [ Date.new(2026, 12, 21), 2, "nao-iniciado", nil ], [ first.due_on, first.weight, first.state, first.done_on ]
    assert_equal [ project.plan_deliverables, project.progress.label ], [ [ first, second ], "0% (0/2), peso 0/3" ]
    assert_equal %w[ deliverable_added deliverable_added ], Event.where(eventable: [ first, second ]).pluck(:action)
    assert_equal 1, PlanChange.where(node_code: "PROJ-1").count
  end

  test "numbers after the deliverables a project already has" do
    assert_equal "PROJ-91.5", acting_as(:owner) { projects(:reforma).add_deliverable(title: "Calçada nova") }.code

    IdSequence.claim("PROJ-91.7")
    assert_equal "PROJ-91.8", acting_as(:owner) { projects(:reforma).add_deliverable(title: "Toldo") }.code
    assert_equal %w[ PROJ-91.1 PROJ-91.2 PROJ-91.3 PROJ-91.4 PROJ-91.5 PROJ-91.8 ], projects(:reforma).plan_deliverables.map(&:code)
  end

  test "refuses a weight under 1, over 1000 or not whole, and an empty title" do
    [ 0, -1, "0", "1.5", 1.5, "peso", nil, 1001, "1001", 2**63, (2**63).to_s ].each do |weight|
      error = assert_raises(Brain::Error::Validation, weight.inspect) { acting_as(:owner) { projects(:reforma).add_deliverable(title: "Algo", weight:) } }
      assert_equal "deliverable_added: peso: use um inteiro de 1 a 1000", error.message
    end
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { projects(:reforma).add_deliverable(title: "a\nb") } }
    assert_empty Event.all

    assert_equal 1000, acting_as(:owner) { projects(:reforma).add_deliverable(title: "O mais pesado", weight: "1000") }.weight
  end

  # test_brain.py::PlanningTests::test_parse_and_progress: marking it done moves the progress.
  test "marks a deliverable done on the day, which moves the progress" do
    deliverable = deliverables(:forno_instalado)
    acting_as(:owner) { deliverable.mark("feito", evidence: "forno aceso na vistoria") }

    assert_equal [ "feito", Date.new(2026, 12, 14) ], [ deliverable.state, deliverable.done_on ]
    assert_equal "75% (2/3), peso 6/8", projects(:reforma).progress.label
    assert_equal({ "before" => { "state" => "nao-iniciado", "done_on" => nil }, "after" => { "state" => "feito", "done_on" => "2026-12-14" },
      "evidence" => "forno aceso na vistoria" }, deliverable.events.sole.particulars)
    assert_empty PlanChange.all
  end

  test "marks it done on the day given, and clears the day for any other state" do
    deliverable = deliverables(:forno_instalado)
    acting_as(:owner) { deliverable.mark("feito", on: "12/12") }
    assert_equal Date.new(2026, 12, 12), deliverable.done_on

    acting_as(:owner) { deliverable.mark("em-andamento") }
    assert_equal [ "em-andamento", nil ], [ deliverable.state, deliverable.done_on ]

    acting_as(:owner) { deliverable.mark("cancelado") }
    assert_equal "50% (1/2), peso 2/4", projects(:reforma).progress.label
  end

  test "undoes a mark by marking back to the state before" do
    deliverable = deliverables(:planta)
    acting_as(:owner) { deliverable.mark("nao-iniciado") }
    before = deliverable.events.sole.particulars["before"]
    acting_as(:owner) { deliverable.mark(before["state"], on: before["done_on"]) }

    assert_equal [ "feito", Date.new(2026, 12, 5) ], [ deliverable.state, deliverable.done_on ]
  end

  test "records nothing when a mark changes nothing, and refuses a state it does not know" do
    acting_as(:owner) { deliverables(:precos).mark("nao-iniciado") }
    assert_empty Event.all

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { deliverables(:precos).mark("pendente") } }
    assert_equal "deliverable_marked: status de entregável inválido: 'pendente'", error.message
  end

  # deliverable.updated is one of Brain 2's fact types: an agent names its source.
  test "refuses an agent's mark without a source" do
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { deliverables(:precos).mark("feito", prov: "observado") } }
    acting_as(:agent) { deliverables(:precos).mark("feito", prov: "observado", source: "SRC-0001") }

    assert_equal [ "observado", "SRC-0001" ], deliverables(:precos).events.sole.slice(:prov, :source).values
  end

  # P4-09 (ADR-0003 class 2's example): a merged PR marks a deliverable done, and the mark is listed among what the agent
  # did alone, with its undo (D-03).
  test "marks a deliverable done on a merged PR, listed among what the agent did alone, and undone and redone in one click each" do
    deliverable = deliverables(:precos)
    acting_as(:unattended) { deliverable.mark("feito", signal: evidences(:pr_receitas), prov: "observado", source: "git") }

    marked = deliverable.events.sole
    assert_equal [ "feito", evidences(:pr_receitas).id ], [ deliverable.state, marked.particulars["evidence_id"] ]
    assert_equal [ marked ], Event.done_alone.to_a

    undone = acting_as(:owner) { marked.undo }.sole
    assert_equal [ "nao-iniciado", nil, :undone ], [ deliverable.reload.state, deliverable.done_on, marked.undo_state ]

    acting_as(:owner) { undone.undo }
    assert_equal [ "feito", Date.new(2026, 12, 14) ], [ deliverable.reload.state, deliverable.done_on ]
  end

  test "takes a signal for a done mark only" do
    %w[ nao-iniciado em-andamento cancelado ].each do |state|
      error = assert_raises(Brain::Error::Validation, state) { acting_as(:agent) { deliverables(:precos).mark(state, signal: evidences(:pr_receitas), prov: "observado", source: "git") } }
      assert_equal [ "deliverable_marked: um sinal forte só marca o entregável como feito", "signal" ], [ error.message, error.details[:field] ]
    end
    assert_empty Event.all
  end

  # P4-09 part B: the rich done mark (D-02) carries how, outcome and win in its event, records the deliverable's win,
  # and its undo takes that win back (D-03), the redo putting both back.
  test "marks done richly on a signal, records the win, and takes it back on the undo and again on the redo" do
    deliverable = deliverables(:precos)
    acting_as(:agent) { deliverable.mark("feito", signal: evidences(:pr_receitas), how: "o PR do cardápio foi mesclado",
      outcome: "cardápio e preços na vitrine", win: "Cardápio de Natal publicado", prov: "observado", source: "git") }

    marked = deliverable.events.find_by!(action: "deliverable_marked")
    win = deliverable.wins.sole
    assert_equal [ "feito", "o PR do cardápio foi mesclado", "cardápio e preços na vitrine", win.code, evidences(:pr_receitas).id ],
      [ deliverable.state, marked.particulars["how"], marked.particulars["outcome"], marked.particulars["win"], marked.particulars["evidence_id"] ]
    assert_equal [ "Cardápio de Natal publicado", "cardápio e preços na vitrine", "receitas-demo#7", deliverable ],
      [ win.title, win.result, win.evidence, win.ref ]
    recorded = win.events.sole
    assert_equal [ "win_recorded", marked.particulars["win_event_id"] ], [ recorded.action, recorded.id ]
    assert Event.done_alone.include?(marked)

    undone = acting_as(:owner) { marked.undo }
    assert_equal [ "nao-iniciado", nil, :undone ], [ deliverable.reload.state, deliverable.done_on, marked.undo_state ]
    withdrawn = Event.find_by!(action: "win_withdrawn", undoes_event_id: recorded.id)
    assert_nil Win.find_by(code: win.code)

    acting_as(:owner) { Event.find_by!(action: "deliverable_marked", undoes_event_id: marked.id).undo }
    acting_as(:owner) { withdrawn.undo }
    restored = Win.find_by!(code: win.code)
    assert_equal [ win.id, win.title, win.result, deliverable.reload.state, :undoable ],
      [ restored.id, restored.title, restored.result, deliverable.state, marked.reload.undo_state ]
    assert_equal [ "observado", "git" ], [ restored.prov, restored.source ], "the win keeps the agent's provenance, not the undoer's"

    # The mark undoes again: its win is the same row, so the win's first event still reaches it.
    acting_as(:owner) { marked.reload.undo }
    assert_not deliverable.reload.done?
    assert_nil Win.find_by(code: win.code)
  end

  test "names the win after the deliverable when only the outcome is given, and keeps what its own win already cited" do
    deliverable = deliverables(:precos)
    acting_as(:owner) { Win.record(title: "Cardápio fechado com a Marina-demo", ref: deliverable, evidence: "nota da reunião") }

    assert_no_difference -> { Win.count } do
      acting_as(:agent) { deliverable.mark("feito", signal: evidences(:pr_receitas), outcome: "preços conferidos", prov: "observado", source: "git") }
    end
    win = deliverable.wins.sole
    assert_equal [ "Cardápio fechado com a Marina-demo", "preços conferidos", "nota da reunião · receitas-demo#7" ],
      [ win.title, win.result, win.evidence ]
    assert_equal "win_revised", deliverable.events.find_by!(action: "deliverable_marked").particulars["win_event_id"].then { Event.find(it).action }
  end

  test "marks done without a win the owner took out, and says why" do
    deliverable = deliverables(:precos)
    win = acting_as(:owner) { Win.record(title: "Cardápio de Natal publicado", ref: deliverable) }
    acting_as(:owner) { win.withdraw }

    acting_as(:agent) { deliverable.mark("feito", signal: evidences(:pr_receitas), win: "Cardápio de Natal publicado",
      outcome: "cardápio na vitrine", prov: "observado", source: "git") }

    marked = deliverable.events.find_by!(action: "deliverable_marked")
    assert deliverable.done?
    assert_empty deliverable.wins
    assert marked.particulars["win_refused"].present?
  end

  # test_brain.py::PlanAddTests::test_edit_gate_and_factual: a deliverable's title, due and weight change without the gate.
  test "revises a deliverable without the gate, before and after" do
    deliverable = deliverables(:vitrine_nova)
    acting_as(:agent) { deliverable.revise(title: "Vitrine refrigerada montada", due: "2027-01-20", weight: 3, prov: "observado") }

    assert_equal [ "Vitrine refrigerada montada", Date.new(2027, 1, 20), 3 ], [ deliverable.title, deliverable.due_on, deliverable.weight ]
    assert_equal({ "title" => "Vitrine nova montada", "due_on" => "2027-01-15", "weight" => 2 }, deliverable.events.sole.particulars["before"])
    assert_empty PlanChange.all

    acting_as(:owner) { deliverable.revise(due: nil) }
    assert_nil deliverable.due_on
  end

  test "refuses a field the deliverable does not have" do
    assert_raises(ArgumentError) { acting_as(:owner) { deliverables(:vitrine_nova).revise(status: "ativo") } }
    assert_raises(ArgumentError) { acting_as(:owner) { deliverables(:vitrine_nova).revise(state: "feito") } }
  end

  # test_plan_remove.py::test_deliverable_and_unknown_node_are_refused: cancelling takes it out of the count instead.
  test "is never removed" do
    assert_not_respond_to deliverables(:alvenaria), :remove
  end

  test "is late while pending and due before today" do
    assert_equal [ true, 1, -1 ], [ deliverables(:precos).late?, deliverables(:precos).days_late, deliverables(:precos).due_in ]
    assert_equal [ false, 0, 4 ], [ deliverables(:forno_instalado).late?, deliverables(:forno_instalado).days_late, deliverables(:forno_instalado).due_in ]
    assert_not deliverables(:planta).late?
    assert_nil deliverables(:visitas).due_in
    assert_equal [ deliverables(:precos) ], Deliverable.late.to_a
    assert_equal [ deliverables(:precos) ], projects(:cardapio_natal).late_deliverables
    assert_equal deliverables(:forno_instalado), projects(:reforma).next_due
  end

  test "finds a deliverable by any form of its code" do
    assert_equal deliverables(:forno_instalado), Deliverable.find_by_code!("P91.3")
    assert_equal deliverables(:forno_instalado), Deliverable.find_deliverable("proj-91.3")
  end
end

require "test_helper"

class WinTest < ActiveSupport::TestCase
  include TaskTestHelper, UndoVoice

  # Brain 2's `delivery` (delivery.recorded, R01-40): the code comes from the sequence, never the caller.
  test "records a win on a task given by any form of its code, and records it" do
    win = acting_as(:owner) do
      Win.record(title: "Cardápio de Natal fechado", ref: "A-0908", result: "12 itens com preço",
        evidence: "cardápio impresso", impact: "Encomendas abertas uma semana antes")
    end

    assert_equal "WIN-0001", win.code
    assert_equal [ tasks(:cardapio), Date.new(2026, 12, 14) ], [ win.ref, win.delivered_on ]
    assert_equal [ "12 itens com preço", "cardápio impresso", "Encomendas abertas uma semana antes" ], [ win.result, win.evidence, win.impact ]
    assert_includes tasks(:cardapio).wins, win

    event = win.events.sole
    assert_equal "win_recorded", event.action
    assert_equal({ "title" => "Cardápio de Natal fechado", "ref" => "TASK-0908", "result" => "12 itens com preço",
      "evidence" => "cardápio impresso", "impact" => "Encomendas abertas uma semana antes" }, event.particulars["after"])
  end

  test "records a win on a task given as a record, or on nothing" do
    acting_as(:owner) do
      assert_equal tasks(:forno), Win.record(title: "Forno conferido", ref: tasks(:forno)).ref
      assert_nil Win.record(title: "Primeira fornada do dia antes das 6h", ref: " ").ref
    end
  end

  test "records a win on a project or a deliverable, given by any form of its code" do
    acting_as(:owner) do
      assert_equal projects(:reforma), Win.record(title: "Reforma entregue", ref: "P91").ref
      assert_equal deliverables(:planta), Win.record(title: "Planta aprovada", ref: "PROJ-91.1").ref
      assert_equal deliverables(:receitas_testadas), Win.record(title: "Receitas aprovadas", ref: deliverables(:receitas_testadas)).ref
    end

    assert_equal "PROJ-91.1", Event.where(action: "win_recorded").order(:id).second.particulars.dig("after", "ref")
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Win.record(title: "Goal cumprido", ref: goals(:sem_sustos)) } }
    assert_raises(ActiveRecord::RecordNotFound) { acting_as(:owner) { Win.record(title: "Nada", ref: "PROJ-91.9") } }
  end

  test "keeps the provenance of the win on it, dated when it happened" do
    owner_win = acting_as(:owner) { Win.record(title: "Forno conferido", occurred_on: Date.new(2026, 12, 11)) }
    agent_win = acting_as(:agent) { Win.record(title: "Vitrine montada", prov: "observado", source: "SRC-0003") }

    assert_equal [ "declarado", "painel", Date.new(2026, 12, 11) ], [ owner_win.prov, owner_win.source, owner_win.delivered_on ]
    assert_equal [ "observado", "SRC-0003" ], [ agent_win.prov, agent_win.source ]
  end

  # P4-09: a withdrawal's redo is the same win (its row, its code, its provenance), so the record it started from still
  # undoes it, from the drawer as from a rich close's undo.
  test "puts a withdrawn win back as it was, and lets its first record take it back again" do
    win = acting_as(:agent) { Win.record(title: "Vitrine montada", ref: tasks(:cardapio), prov: "observado", source: "SRC-0003") }
    recorded = win.events.sole

    withdrawn = acting_as(:owner) { recorded.undo }.sole
    acting_as(:owner) { withdrawn.undo }

    restored = Win.find_by!(code: win.code)
    assert_equal [ win.id, "observado", "SRC-0003", tasks(:cardapio) ], [ restored.id, restored.prov, restored.source, restored.ref ]
    assert recorded.reload.undoable?

    acting_as(:owner) { recorded.undo }
    assert_not Win.exists?(win.id)
  end

  # #55's sweep: a win leaves by the owner's act, so bringing it back is his.
  test "refuses an agent alone and an unattended run the return of a win the owner took out" do
    acting_as(:owner) { wins(:farinha).withdraw }

    assert_owner_undoes_alone wins(:farinha),
      "win_recorded: trazer de volta a conquista WIN-0901, que saiu por decisão do dono, é dele, na sessão dele ou repassado com a fala dele"
  end

  # test_brain.py::LedgerTests::test_agent_needs_source (R01-24): delivery.recorded is one of Brain 2's fact types.
  test "refuses an agent's win without a source" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { Win.record(title: "Vitrine montada", prov: "observado") } }

    assert_equal [ "win_recorded: source obrigatório (artefato/RAW de onde veio)", "source" ], [ error.message, error.details[:field] ]
    assert_not Win.exists?(title: "Vitrine montada")
  end

  test "refuses a ref that is not a task, a deliverable or a project" do
    acting_as(:owner) do
      [ "DEC-0901", "não é código", decisions(:forno_misto) ].each do |ref|
        error = assert_raises(Brain::Error::Validation, ref.inspect) { Win.record(title: "Forno conferido", ref:) }
        assert_equal "ref", error.details[:field]
      end
      assert_raises(ActiveRecord::RecordNotFound) { Win.record(title: "Forno conferido", ref: "TASK-0999") }
    end
    assert_empty Event.all
  end

  test "refuses a win without a title" do
    acting_as(:owner) do
      [ nil, "", "\u2029" ].each do |title|
        assert_raises(ActiveRecord::RecordInvalid, title.inspect) { Win.record(title:) }
      end
    end
    assert_empty Event.all
  end

  # Rich auto-close (D-02) writes into the win: what moved and why it matters.
  test "revises a win with the before and after of what changed" do
    win = wins(:vitrine_natal)
    acting_as(:agent) do
      win.revise(ref: "TASK-0907", result: "Vitrine nova com luz quente", impact: "Os panetones vendem da calçada",
        prov: "observado", source: "SRC-0004")
    end

    assert_equal [ tasks(:vitrine), "Vitrine nova com luz quente", "Os panetones vendem da calçada" ], [ win.reload.ref, win.result, win.impact ]

    event = win.events.sole
    assert_equal "win_revised", event.action
    assert_equal({ "ref" => nil, "result" => nil, "impact" => nil }, event.particulars["before"])
    assert_equal({ "ref" => "TASK-0907", "result" => "Vitrine nova com luz quente", "impact" => "Os panetones vendem da calçada" }, event.particulars["after"])
  end

  test "revises back to the before it recorded" do
    win = wins(:farinha)
    acting_as(:owner) { win.revise(impact: "Natal sem falta de pão") }
    before = win.events.sole.particulars["before"].symbolize_keys

    acting_as(:owner) { win.revise(**before) }

    assert_equal "Nenhum dia sem pão na semana do Natal", win.reload.impact
    assert_equal %w[ win_revised win_revised ], win.events.pluck(:action)
  end

  test "records nothing when a revision changes nothing" do
    acting_as(:owner) { wins(:farinha).revise(result: "Estoque do moinho para o mês inteiro", ref: "TASK-0906") }

    assert_empty Event.all
  end

  test "refuses a revision of what is not the win's to revise" do
    assert_raises(ArgumentError) { acting_as(:owner) { wins(:farinha).revise(code: "WIN-0002") } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { wins(:farinha).revise(ref: "GOAL-1") } }
    assert_raises(ActiveRecord::RecordInvalid) { acting_as(:owner) { wins(:farinha).revise(title: "") } }

    assert_equal [ tasks(:farinha), "Farinha de trigo garantida para dezembro" ], [ wins(:farinha).reload.ref, wins(:farinha).title ]
    assert_empty Event.all
  end
end

require "test_helper"

# The record leg (P5-05, spec/05 §4), the cases of Brain 2's test_route.py `LedgerLinesTests` on the bakery's records,
# read on Monday 14 December 2026: the overdue tasks, a named record's line, the cap of three, the people's own overdue
# tasks, what is due by its thing and its person, silence for a question of context or of what Brain cannot tell; each line cites its code and carries its record's provenance.
class Memory::RecordLegTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper

  test "answers what is overdue, oldest due first, citing each task, never a parked one" do
    parts = parts_for("o que está atrasado?")

    assert_operator parts.size, :<=, 3
    assert_equal "TASK-0908", parts.first.code
    assert_equal "Fechar o cardápio de Natal · atrasada (vence 2026-12-12) · dono voce", parts.first.excerpt
    assert_equal [ "record", "[declarado]" ], [ parts.first.leg, parts.first.label ]
    assert_not_includes parts.map(&:code), "TASK-0905", "parked"
  end

  test "answers a named record with its line" do
    decision = parts_for("como está a DEC-0901?").sole
    assert_equal [ "DEC-0901", "[declarado]" ], [ decision.code, decision.label ]
    assert_equal "Manter o forno a lenha na reforma · substituida · 2026-11-30", decision.excerpt

    task = parts_for("e a TASK-0903?").sole
    assert_equal "Receber o orçamento do forno novo · aguardando · vence 2026-12-16 · dono caio-demo", task.excerpt

    assert_match(/\AReforma da loja · ativo · /, parts_for("como anda o projeto de reforma da loja?").first.excerpt)
    assert_match(/\APlanta da reforma aprovada · /, parts_for("e o P91.1?").sole.excerpt)
    assert_match(/\AFarinha de trigo garantida para dezembro · entregue em /, parts_for("e a WIN-0901?").sole.excerpt)
  end

  test "keeps a record's own provenance on its line" do
    assert_equal "[observado]", parts_for("e a DEC-0902?").sole.label
  end

  test "answers a person's own overdue tasks, and nobody else's" do
    assert_empty parts_for("o que está atrasado com o Caio-demo?"), "nothing of caio-demo's is late yet"
    assert_empty parts_for("e a Sônia-demo?")

    travel_to Time.utc(2026, 12, 17, 15)
    parts = parts_for("o que está atrasado com o Caio-demo?")
    assert_equal [ "TASK-0903" ], parts.map(&:code)
    assert_equal "Receber o orçamento do forno novo · atrasada (vence 2026-12-16) · dono caio-demo", parts.sole.excerpt
    assert_equal [ "TASK-0901" ], parts_for("o que está atrasado com o Caio-demo na TASK-0901?").map(&:code), "a code names the record alone"
  end

  test "answers nothing of anyone's for what it names and Brain cannot tell" do
    assert_empty parts_for("o que está atrasado com o Chef-demo?"), "Chef-demo names two people"
    assert_empty parts_for("quando vence o bolo do Chef-demo?")
    assert_empty parts_for("qual o status da TASK-9999?")
    assert_empty parts_for("quando vence a TASK-9999?")
  end

  # Issue #368: the task asked for by its thing and its person, late or not.
  test "answers when something is due by the person and the thing named, late or not" do
    budget = "Receber o orçamento do forno novo · aguardando · vence 2026-12-16 · dono caio-demo"
    [ "quando vence o orçamento do Caio-demo?", "QUANDO VENCE O ORÇAMENTO DO CAIO-DEMO?", "quando o Caio-demo entrega o orçamento?", "quando vencem os orçamentos do Caio-demo?",
      "qual é o prazo do orçamento do forno com o Caio-demo?", "quais os prazos do Caio-demo?", "quando fica pronto o orçamento do forno novo?" ].each do |text|
      assert_equal [ budget ], parts_for(text).map(&:excerpt), text
    end

    assert_equal "TASK-0908", parts_for("quando vence o cardápio de Natal?").first.code, "the task with the date before the project of that name"
    assert_equal %w[ TASK-0908 TASK-0903 TASK-0901 ], parts_for("quais os prazos da semana?").map(&:code), "the soonest first"
    assert_equal %w[ TASK-0903 ], parts_for("quando vence a TASK-0903?").map(&:code)
  end

  test "answers nothing when no task is of all that is asked about" do
    [ "quando vence o aluguel do Caio-demo?", "quando vence o orçamento da vitrine do Caio-demo?", "quando vence o orçamento da Marina-demo?",
      "quando venceu o aluguel?", "quando vence a fermentação de centeio?" ].each { assert_empty parts_for(it), it }
  end

  test "reads a name in capitals as the thing asked about, never as a small word" do
    acting_as(:owner) { Task.open(title: "Pagar o DAS de dezembro", due_on: Date.new(2026, 12, 20), not_duplicate_of: Task.pluck(:code)) }

    assert_equal [ "Pagar o DAS de dezembro" ], parts_for("quando vence o DAS?").map { it.excerpt.split(" · ").first }
    assert_empty parts_for("quando vence o IPTU?")
  end

  test "keeps at most three lines" do
    acting_as(:owner) do
      5.times { Task.open(title: "Atrasada #{it} da reforma", due_on: Date.new(2026, 12, it + 1), not_duplicate_of: Task.pluck(:code)) }
    end

    parts = parts_for("o que está atrasado?")
    assert_equal 3, parts.size
    assert_equal [ "Atrasada 0 da reforma", "Atrasada 1 da reforma", "Atrasada 2 da reforma" ], parts.map { it.excerpt.split(" · ").first }
    assert_equal 1, parts_for("o que está atrasado?", limit: 1).size
  end

  test "stays silent for a question of context, and when nothing is overdue" do
    assert_empty parts_for("por que escolhemos o forno misto?")

    travel_to Time.utc(2026, 11, 1, 15)
    assert_empty parts_for("o que está atrasado?")
  end

  test "keeps line and paragraph separators of a title on its line" do
    title = "Conferir o forno às 5h\u0085amanhã"
    task = acting_as(:owner) { Task.open(title:, due_on: Date.new(2026, 12, 10), not_duplicate_of: Task.pluck(:code)) }

    assert_equal "#{title} · atrasada (vence 2026-12-10) · dono voce", parts_for("o que está atrasado?").find { it.code == task.code }.excerpt
  end

  private
    def parts_for(text, limit: 3)
      Memory::RecordLeg.new(Memory::Question.new(text)).parts(limit:)
    end
end

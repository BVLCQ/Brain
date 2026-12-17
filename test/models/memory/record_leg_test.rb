require "test_helper"

# The record leg (P5-05, spec/05 §4), the cases of Brain 2's test_route.py `LedgerLinesTests` on the bakery's records,
# read on Monday 14 December 2026: the overdue tasks, a named record's line, the cap of three, the people's own overdue
# tasks, silence for a question of context; each line cites its code and carries its record's provenance.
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

  test "answers a person's overdue tasks first, then, naming no record, anyone's, up to three lines" do
    travel_to Time.utc(2026, 12, 17, 15)

    parts = parts_for("o que está atrasado com o Caio-demo?")
    assert_equal [ "TASK-0903", "TASK-0908" ], parts.map(&:code)
    assert_equal "Receber o orçamento do forno novo · atrasada (vence 2026-12-16) · dono caio-demo", parts.first.excerpt
    assert_equal "Fechar o cardápio de Natal · atrasada (vence 2026-12-12) · dono voce", parts.last.excerpt,
      "anyone's overdue task names its owner, so it is never read as the person's"
    assert_equal [ "TASK-0901" ], parts_for("o que está atrasado com o Caio-demo na TASK-0901?").map(&:code), "a code names the record alone"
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

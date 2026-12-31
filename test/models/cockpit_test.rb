require "test_helper"

# Início, the Cockpit (E-08, E-20; Brain 2's model.counts and _agenda, and core.js V.home and homeGoals).
class CockpitTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "shows three numbers: the owner's open tasks, the late ones and what others owe" do
    assert_equal({ mine_open: 3, mine_overdue: 1, waiting_open: 1 }, Cockpit.new.numbers)
    assert_equal [ "Minhas abertas", "Minhas tarefas atrasadas", "Me devem" ], Cockpit::NUMBERS.map { Cockpit.new.number_label(it) }
  end

  # Q-35, B: a number is what it opens, whatever is put off.
  test "gives each number as the filter of Tarefas it opens counts and shows it, with tasks parked and with none" do
    parked = -> { acting_as(:owner) { tasks(:cardapio).park } }
    none = -> { acting_as(:owner) { Task.parked.each(&:unpark) } }

    { -> { } => 3, parked => 2, none => 4 }.each do |change, open|
      instance_exec(&change)
      numbers = Cockpit.new.numbers
      shown = numbers.to_h do |key, _|
        board = Task::Board.new(filters: HomeHelper::NUMBER_FILTERS.fetch(key))
        cards = key == :waiting_open ? board.waiting : board.columns.flat_map(&:cards)
        assert_equal cards.size, board.kpis.fetch(board.filters.sole), key.to_s
        [ key, cards.size ]
      end

      assert_equal [ open, shown ], [ numbers[:mine_open], numbers ]
    end
  end

  test "takes the review queue's top five, the first one expanded" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    acting_as(:agent) do
      Question.ask(text: "Qual farinha para o panetone?", **provenance_of(:agent))
      Question.ask(text: "Quem entrega a lenha?", **provenance_of(:agent))
    end
    needs = Cockpit.new.needs_you

    assert_equal ReviewQueue.new.items.first(5).map(&:code), needs.map { it.item.code }
    assert_equal 5, needs.size
    assert_equal [ true, false, false, false, false ], needs.map(&:expanded)
  end

  test "says how long each item waited, where it opens, and links its source only when Brain holds the original" do
    proposals(:reestimar_forno_novo).update_column(:source, "SRC-0901")
    # The permission question settled, so the pair reaches the top five the cockpit shows.
    acting_as(:owner) { questions(:github_issue).drop(reason: "não") }
    needs = Cockpit.new.needs_you.index_by { it.item.code }

    assert_equal [ 3, "/revisao/PROP-0901", "/documentos/SRC-0901" ], needs["PROP-0901"].to_h.values_at(:age_days, :path, :source_path)
    assert_equal [ "/revisao/ASK-0901", nil ], needs["ASK-0901"].to_h.values_at(:path, :source_path)

    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    assert_nil Cockpit.new.needs_you.find { it.item.kind == "dupe" }.path, "a duplicate pair has no page of its own"
  end

  test "counts the whole review queue beside its top five" do
    assert_equal ReviewQueue.new.total, Cockpit.new.needs_total
    acting_as(:agent) { 3.times { Question.ask(text: "Qual forno para a broa #{it}?", **provenance_of(:agent)) } }

    assert_equal ReviewQueue.new.total, Cockpit.new.needs_total
    assert_operator Cockpit.new.needs_total, :>, Cockpit::NEEDS
  end

  test "counts what the agent did alone today and nobody undid" do
    assert_equal 0, Cockpit.new.done_alone
    acting_as(:agent) do
      [ tasks(:forno), tasks(:centeio) ].each { it.close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    end
    assert_equal 2, Cockpit.new.done_alone

    acting_as(:owner) { Event.done_alone.first.undo }
    assert_equal 1, Cockpit.new.done_alone
  end

  test "lists today and the next seven days, the late included, tasks and deliverables in date order" do
    agenda = Cockpit.new.agenda

    assert_equal [
      [ "2026-12-01", "ação", "TASK-0905", nil, 0, "aberta" ],
      [ "2026-12-12", "ação", "TASK-0908", "PROJ-92", 2, "fazendo" ],
      [ "2026-12-13", "entregável", "PROJ-92.2", "PROJ-92", 1, "nao-iniciado" ],
      [ "2026-12-18", "entregável", "PROJ-91.3", "PROJ-91", 0, "nao-iniciado" ],
      [ "2026-12-18", "ação", "TASK-0901", nil, 0, "aberta" ]
    ], agenda.map { [ it.date.iso8601, it.kind, it.id, it.project, it.overdue_days, it.status ] }
  end

  test "stops the agenda at the seventh day" do
    acting_as(:owner) do
      Task.open(title: "Pagar o gás", due_on: "2026-12-21")
      Task.open(title: "Renovar o alvará", due_on: "2026-12-22")
    end

    assert_includes Cockpit.new.agenda.map(&:id), "TASK-0001"
    assert_not_includes Cockpit.new.agenda.map(&:id), "TASK-0002"
  end

  test "shows a blocked task in the agenda as blocked" do
    tasks(:forno_novo).update!(due_on: Date.new(2026, 12, 15))

    assert_equal "bloqueada", Cockpit.new.agenda.find { it.id == "TASK-0902" }.status
  end

  test "lists the wins and the deliverables done in the last 30 days, newest first" do
    acting_as(:owner) { Win.record(title: "Forno antigo vendido", occurred_on: Date.new(2026, 11, 13)) }
    wins = Cockpit.new.recent_wins

    assert_equal [ [ "2026-12-12", "entrega", "WIN-0902" ], [ "2026-12-09", "entrega", "WIN-0901" ], [ "2026-12-09", "entregável", "PROJ-92.1" ],
      [ "2026-12-05", "entregável", "PROJ-91.1" ] ], wins.map { [ it.date.iso8601, it.kind, it.id ] }
    assert_equal [ "resultado não declarado", "PROJ-92" ], [ wins.first.result, wins.third.project ]
  end

  test "lists the seven newest wins, and reads no more of them" do
    record = ->(numbers) { numbers.each { |number| Win.create!(code: "WIN-8#{number}", title: "Fornada #{number}", delivered_on: Current.today) } }
    record.(101..110)
    before = rows_in { Cockpit.new.recent_wins }
    record.(111..130)

    assert_equal (124..130).map { "WIN-8#{it}" }.reverse, Cockpit.new.recent_wins.map(&:id)
    assert_equal before, rows_in { Cockpit.new.recent_wins }
  end

  test "shows a deliverable a win already names once, as the win" do
    acting_as(:owner) { Win.record(title: "Planta aprovada pela prefeitura", ref: "PROJ-91.1", occurred_on: Date.new(2026, 12, 6)) }

    assert_equal %w[ WIN-0902 WIN-0901 PROJ-92.1 WIN-0001 ], Cockpit.new.recent_wins.map(&:id)
    assert_equal "PROJ-91", Cockpit.new.recent_wins.last.project
  end

  test "shows each goal with its progress, health and the next deliverable or the late one" do
    goals = Cockpit.new.goals

    assert_equal %w[ GOAL-91 GOAL-92 GOAL-93 ], goals.map(&:id)
    assert_equal [ 31, "em-risco", "em risco", "PROJ-92.2 venceu há 1d (Cardápio e precificação)", [ "PROJ-92.2", Date.new(2026, 12, 13), 1 ] ],
      goals.first.to_h.values_at(:pct, :health, :health_label, :health_reason).push(goals.first.next.to_h.values_at(:id, :due, :overdue_days))
    assert_equal [ 0, "travado", "PROJ-93.1", 0 ], [ goals.second.pct, goals.second.health, goals.second.next.id, goals.second.next.overdue_days ]
  end

  test "shows a goal with no projects as on track, with nothing next" do
    goal = Cockpit.new.goals.third

    assert_equal [ nil, "depois", nil ], [ goal.pct, goal.health, goal.next ]
    acting_as(:owner) { Goal.add(title: "Curso de confeitaria para a equipe") }
    assert_equal [ "GOAL-1", nil, "em-dia", "", nil ], Cockpit.new.goals.first.to_h.values_at(:id, :pct, :health, :health_reason, :next)
  end

  test "brings today's brief, and none when the agent wrote none today" do
    assert_equal narratives(:brief_hoje), Cockpit.new.brief
    travel_to Time.utc(2026, 12, 15, 15)
    assert_nil Cockpit.new.brief
  end

  test "reads the same Cockpit for every presence" do
    cockpits = PRESENCE_CASES.keys.map { |who| acting_as(who) { Cockpit.new.to_h.except(:needs_you).merge(needs: Cockpit.new.needs_you.map { it.item.code }) } }

    assert_equal 1, cockpits.uniq.size
  end

  test "asks the database the same number of times however many tasks there are" do
    before = queries_in { Cockpit.new.to_h }
    acting_as(:owner) { [ "Assar broas", "Fatiar pão de forma", "Rotular geleias" ].each { Task.open(title: it, due_on: "2026-12-16") } }

    assert_equal before, queries_in { Cockpit.new.to_h }
  end
end

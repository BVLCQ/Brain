require "test_helper"

# Tarefas as Brain 2's panel shows it (core.js V.todo, todoKpiHit; test_issue176_todo_kpis.py): five columns, eight KPIs
# counted with the predicate their filter uses, what others owe with its age, and what the owner only watches.
class Task::BoardTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "lays the bakery's tasks out in Brain 2's five columns" do
    columns = Task::Board.new.columns

    assert_equal %w[ depois aberta fazendo aguardando fechada ], columns.map(&:key)
    assert_equal [ %w[ TASK-0905 ], %w[ TASK-0901 ], %w[ TASK-0908 ], %w[ TASK-0902 ], %w[ TASK-0906 ] ], columns.map { it.cards.map(&:id) }
    assert_equal [ "Depois", "A fazer", "Fazendo", "Bloqueada / aguardando", "Feita (14 dias)" ], columns.map(&:label)
  end

  test "counts the eight KPIs of Brain 2's strip, labelled as there" do
    board = Task::Board.new

    assert_equal({ "abertas" => 3, "atrasadas" => 1, "vencem" => 1, "fazendo" => 1, "bloqueadas" => 1, "depois" => 1, "outros" => 1, "feitas" => 1 },
      board.kpis)
    assert_equal [ "Abertas", "Minhas atrasadas", "Vencem em 7 dias", "Fazendo", "Bloqueadas / aguardando", "Depois", "Aguardando outros", "Feitas 14d" ],
      Task::Board::KPIS.map { board.kpi_label(it) }
  end

  # test_overdue_is_atrasada_not_vencendo
  test "counts an overdue task as atrasada, never as vencendo" do
    late = card(overdue_days: 3, status: "aberta", due_in: -3)
    soon = card(overdue_days: 0, status: "fazendo", due_in: 4)

    assert_equal [ true, false ], hits([ late, soon ], "atrasadas")
    assert_equal [ false, true ], hits([ late, soon ], "vencem")
    assert_equal [ false, true ], hits([ late, soon ], "fazendo")
  end

  # test_parked_depois_and_waiting_outros_stay_apart
  test "keeps the parked tasks under depois and what others owe under outros" do
    parked = card(parked: true)
    waiting = card(list: "waiting", overdue_days: 2)

    assert_equal [ true, false ], hits([ parked, waiting ], "depois")
    assert_equal [ false, false ], hits([ parked, waiting ], "abertas")
    assert_equal [ false, true ], hits([ parked, waiting ], "outros")
    assert_equal [ false, false ], hits([ parked, waiting ], "atrasadas")
  end

  # test_feitas_14d_ignores_older_closed
  test "counts as feitas only what closed in the last 14 days" do
    travel_to Time.utc(2026, 11, 25, 15)
    fresh = card(open: false, status: "fechada", closed: Date.new(2026, 11, 20))
    old = card(open: false, status: "fechada", closed: Date.new(2026, 10, 1))
    edge = card(open: false, status: "fechada", closed: Date.new(2026, 11, 11))

    assert_equal [ true, false, true ], hits([ fresh, old, edge ], "feitas")
    assert_not Task::Board.new.hit?(fresh, "desconhecida")
  end

  test "moves a task out of Bloqueada once its blocker closes, and holds a task waiting on someone without a blocker" do
    acting_as(:owner) do
      tasks(:orcamento_forno).close
      tasks(:forno).edit(status: "aguardando")
    end
    columns = Task::Board.new.columns.to_h { [ it.key, it.cards.map(&:id) ] }

    assert_equal %w[ TASK-0902 ], columns["aberta"]
    assert_equal %w[ TASK-0901 ], columns["aguardando"]
  end

  test "sorts each column by due date, the high priority first on the same day, and the undated last" do
    acting_as(:owner) do
      Task.open(title: "Pesar o sal grosso", due_on: "2026-12-18")
      Task.open(title: "Comprar fermento seco", due_on: "2026-12-16", priority: "normal")
      Task.open(title: "Untar assadeiras", due_on: "2026-12-16", priority: "alta")
      Task.open(title: "Encerar o balcão")
    end

    assert_equal %w[ TASK-0003 TASK-0002 TASK-0901 TASK-0001 TASK-0004 ], Task::Board.new.columns.second.cards.map(&:id)
  end

  test "keeps to one project, with what others owe in it" do
    board = Task::Board.new(project: "proj-91")

    assert_equal [ [], [], [], %w[ TASK-0902 ], [] ], board.columns.map { it.cards.map(&:id) }
    assert_equal({ "abertas" => 1, "atrasadas" => 0, "vencem" => 0, "fazendo" => 0, "bloqueadas" => 1, "depois" => 0, "outros" => 1, "feitas" => 0 },
      board.kpis)
    assert_empty board.watching
  end

  test "lists what others owe with its age in days, oldest first" do
    acting_as(:owner) do
      Task.open(title: "Enviar o recibo do aluguel", owner: "sonia-demo", occurred_on: Date.new(2026, 12, 1))
      tasks(:orcamento_forno).edit(priority: "alta", occurred_on: Date.new(2026, 12, 12))
    end
    waiting = Task::Board.new.waiting

    assert_equal [ [ "TASK-0001", 13 ], [ "TASK-0903", 2 ] ], waiting.map { [ it.id, it.aging_days ] }
    assert_equal %w[ TASK-0904 ], Task::Board.new.watching.map(&:id)
  end

  # L-21: the owner may wait on or watch his own task; it is accepted, and shows among what others owe.
  test "shows the owner's own task on the waiting list among what others owe" do
    acting_as(:owner) { Task.open(title: "Buscar a lenha no sítio", list: "waiting") }
    board = Task::Board.new

    assert_includes board.waiting.map(&:id), "TASK-0001"
    assert_equal 2, board.kpis["outros"]
    assert_not_includes board.columns.flat_map(&:cards).map(&:id), "TASK-0001"
  end

  test "keeps titles with line and paragraph separators as they were written" do
    title = "Pão\u2028de\u2029mel\u0085de Natal"
    acting_as(:owner) { Task.open(title:) }

    assert_includes Task::Board.new.columns.second.cards.map(&:title), title
  end

  test "is empty for a project with no tasks" do
    board = Task::Board.new(project: "PROJ-93")

    assert board.columns.all? { it.cards.empty? }
    assert_equal Task::Board::KPIS.index_with(0), board.kpis
  end

  test "keeps to the cards one KPI counts when filtered by it, and counts every KPI over everything" do
    board = Task::Board.new(filters: "atrasadas")

    assert_equal %w[ atrasadas ], board.filters
    assert_equal [ [], [], %w[ TASK-0908 ], [], [] ], board.columns.map { it.cards.map(&:id) }
    assert_equal Task::Board.new.kpis, board.kpis
  end

  test "ignores a filter that is not one of the KPIs" do
    [ nil, "", ",", "todas", "<script>", "Abertas", "abertas\u2028", [], { "x" => "abertas" }.to_s ].each do |filters|
      board = Task::Board.new(filters:)

      assert_empty board.filters, filters.inspect
      assert_equal 5, board.columns.sum { it.cards.size }
    end
  end

  test "shows what any of the chosen KPIs counts, a task that two of them count once" do
    acting_as(:owner) { tasks(:forno).edit(status: "fazendo") }
    board = Task::Board.new(filters: "vencem,fazendo")

    assert_equal [ 1, 2 ], board.kpis.values_at("vencem", "fazendo")
    assert_equal %w[ TASK-0908 TASK-0901 ], board.columns.flat_map(&:cards).map(&:id)
    assert_equal Task::Board.new.kpis, board.kpis
  end

  test "keeps the known KPIs of an address, each once and in the strip's order" do
    [ "fazendo,vencem", "vencem,fazendo,vencem", "todas,fazendo,,vencem,<script>", %w[ fazendo vencem ], %w[ fazendo,vencem vencem ] ].each do |filters|
      assert_equal %w[ vencem fazendo ], Task::Board.new(filters:).filters, filters.inspect
    end
  end

  test "keeps the board, what others owe and what the owner watches by the filter" do
    parts = %i[ columns waiting watching ]

    assert_equal [ true, true, true ], parts.map { Task::Board.new.shows?(it) }
    assert_equal [ false, true, false ], parts.map { Task::Board.new(filters: "outros").shows?(it) }
    assert_equal [ true, false, false ], parts.map { Task::Board.new(filters: "fazendo").shows?(it) }
    assert_equal [ true, true, false ], parts.map { Task::Board.new(filters: "fazendo,outros").shows?(it) }
    assert_not Task::Board.new.shows?(:anything)
  end

  test "names a held card's open blockers, its owner and its suggested due" do
    cards = Task::Board.new.columns.flat_map(&:cards).index_by(&:id)
    waiting = Task::Board.new.waiting.first

    assert_equal %w[ TASK-0903 ], cards["TASK-0902"].blocked_by
    assert_empty cards["TASK-0901"].blocked_by
    assert_equal [ "caio-demo", "Caio-demo", true ], [ waiting.owner, waiting.owner_name, waiting.due_suggested ]
    assert_equal 90, cards["TASK-0901"].effort
  end

  test "reads the same board for every presence" do
    boards = PRESENCE_CASES.keys.map { |who| acting_as(who) { Task::Board.new.to_h } }

    assert_equal 1, boards.uniq.size
  end

  test "asks the database the same number of times however many tasks there are" do
    before = queries_in { Task::Board.new.to_h }
    acting_as(:owner) do
      [ "Assar broas", "Fatiar pão de forma", "Embalar biscoitos", "Rotular geleias" ].each { Task.open(title: it, due_on: "2026-12-20") }
      Task.open(title: "Cobrar a entrega de ovos", owner: "heitor-demo").add_note("prometeu para sexta")
    end

    assert_equal before, queries_in { Task::Board.new.to_h }
    assert_operator before, :<=, 6
  end

  private
    def card(**attributes)
      Task::Board::Card.new(id: "TASK-0001", title: "Cartão", owner: "voce", owner_name: "Você (demo)", list: "mine", status: "aberta",
        open: true, parked: false, blocked: false, blocked_by: [], due: nil, due_suggested: false, due_in: nil, overdue_days: 0, aging_days: 0,
        priority: "normal", effort: nil, project: nil, closed: nil, **attributes)
    end

    def hits(cards, key)
      board = Task::Board.new
      cards.map { board.hit?(it, key) }
    end
end

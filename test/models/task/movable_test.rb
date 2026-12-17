require "test_helper"

# Moving a card between the board's columns (E-20): Brain 2's dropPlan (brainlib/assets/src/extra.js:892-908), ported
# from the panel's JavaScript into the model, so the board only shows the model's answer. Each move records the verbs it
# means, in one transaction, and a refused one records nothing.
class Task::MovableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "reads the board's column the way the board does" do
    assert_equal({ "TASK-0901" => "aberta", "TASK-0902" => "aguardando", "TASK-0905" => "depois", "TASK-0908" => "fazendo", "TASK-0906" => nil },
      %w[ TASK-0901 TASK-0902 TASK-0905 TASK-0908 TASK-0906 ].index_with { Task.find_by_code!(it).board_column })
  end

  test "moves to a status column by changing the status, and to Bloqueada / aguardando as aguardando" do
    task = tasks(:forno)

    acting_as(:owner) { task.move_to("fazendo") }
    assert_equal "fazendo", task.reload.status
    acting_as(:owner) { task.move_to("aguardando") }
    assert_equal "aguardando", task.reload.status
    acting_as(:owner) { task.move_to("aberta") }
    assert_equal "aberta", task.reload.status

    assert_equal [ %w[ aberta fazendo ], %w[ fazendo aguardando ], %w[ aguardando aberta ] ],
      task.events.order(:id).map { it.particulars.values_at("before", "after").map { it["status"] } }
  end

  test "parks a doing task and puts it back to A fazer, in one change (Brain 2's --park --status aberta)" do
    task = tasks(:cardapio)

    acting_as(:owner) { task.move_to("depois") }

    assert task.reload.parked?
    assert_equal "aberta", task.status
    assert_equal %w[ task_parked task_updated ], task.events.order(:id).pluck(:action)
    assert_equal "depois", task.board_column
  end

  test "unparks on the way out of Depois, and sets the column's status" do
    task = tasks(:centeio)

    acting_as(:owner) { task.move_to("fazendo") }

    assert_not task.reload.parked?
    assert_equal "fazendo", task.status
    assert_equal %w[ task_unparked task_updated ], task.events.order(:id).pluck(:action)
  end

  test "records nothing for a move to the column the task is in" do
    assert_no_difference -> { Event.count } do
      acting_as(:owner) do
        tasks(:forno).move_to("aberta")
        tasks(:forno_novo).move_to("aguardando")
        tasks(:centeio).move_to("depois")
      end
    end
  end

  test "refuses a task whose blocker is open to A fazer and Fazendo, with Brain 2's words, and takes it to Depois" do
    task = tasks(:forno_novo)

    %w[ aberta fazendo ].each do |column|
      error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { task.move_to(column) } }
      assert_equal "task_updated: TASK-0902 segue bloqueada por TASK-0903 — resolva o bloqueio para movê-la", error.message
      assert_equal "column", error.details[:field]
    end
    assert_empty Event.all

    acting_as(:owner) { task.move_to("depois") }
    assert task.reload.parked?
  end

  test "moves a task whose blockers are all closed as any other" do
    acting_as(:owner) { tasks(:orcamento_forno).close(how: "chegou") }

    acting_as(:owner) { tasks(:forno_novo).reload.move_to("fazendo") }

    assert_equal "fazendo", tasks(:forno_novo).reload.status
  end

  test "refuses a task of another list, a closed or dropped one, and a column that is not one, recording nothing" do
    {
      tasks(:orcamento_forno) => [ "fazendo", "só as tarefas da lista Minhas mudam de coluna — TASK-0903 está em Aguardando de outros" ],
      tasks(:das) => [ "aberta", "só as tarefas da lista Minhas mudam de coluna — TASK-0904 está em Observando" ],
      tasks(:farinha) => [ "aberta", "TASK-0906 não está aberta (Feita) — reabrir pede um motivo" ],
      tasks(:vitrine) => [ "depois", "TASK-0907 não está aberta (Descartada) — reabrir pede um motivo" ],
      tasks(:forno) => [ "fechada", "coluna 'fechada' não existe — as colunas são depois, aberta, fazendo, aguardando" ]
    }.each do |task, (column, message)|
      error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { task.move_to(column) } }
      assert_equal "task_updated: #{message}", error.message
    end

    assert_empty Event.all
  end

  # Every presence: a status move is a fact anyone present may record, with its provenance; Depois is the owner's
  # alone (Parkable), so an agent alone is refused it and an unattended run is not even present for it (D-10).
  test "lets every presence move by status, and only the owner's voice to and from Depois" do
    %i[ owner relay agent unattended system ].each do |who|
      task = acting_as(:owner) { Task.open(title: "Mover o cartão #{who}") }
      acting_as(who) { task.move_to("fazendo", **provenance_of(who)) }
      assert_equal "fazendo", task.reload.status, who
    end

    { owner: nil, relay: nil, agent: Brain::Error::Validation, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      task = acting_as(:owner) { Task.open(title: "Estacionar o cartão #{who}") }

      if refusal
        assert_raises(refusal, who.to_s) { acting_as(who) { task.move_to("depois", **provenance_of(who)) } }
        assert_not task.reload.parked?, who
      else
        acting_as(who) { task.move_to("depois") }
        assert task.reload.parked?, who
      end
    end
  end

  test "undoes a move to Depois whole: parked and status back, newest first" do
    task = tasks(:cardapio)
    acting_as(:owner) { task.move_to("depois") }

    acting_as(:owner) { Event.undo_together(task.events.order(id: :desc).to_a) }

    assert_not task.reload.parked?
    assert_equal "fazendo", task.status
  end

  test "names a card's neighbours: the column before, and after unless it is Feita; a done card has none" do
    assert_equal [ nil, "aberta" ], Task::Board.neighbours("depois")
    assert_equal [ "depois", "fazendo" ], Task::Board.neighbours("aberta")
    assert_equal [ "fazendo", nil ], Task::Board.neighbours("aguardando")
    assert_equal [ nil, nil ], Task::Board.neighbours("fechada")
  end
end

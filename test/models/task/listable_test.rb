require "test_helper"

# The list rules (G-10, L-21; Brain 2's core._action_owner, R01-50…R01-58).
class Task::ListableTest < ActiveSupport::TestCase
  include TaskTestHelper

  # test_brain.py::MineIsAlwaysTheBrainOwnerTests::test_mine_fills_the_owner_and_eu_means_the_brain_owner.
  test "puts a task with no owner on mine, owned by the owner" do
    # Six different tasks, or the duplicate check (G-08) would refuse the second.
    titles = [ "Pesar a farinha", "Peneirar o fubá", "Medir o açúcar", "Separar os ovos", "Derreter a manteiga", "Ralar o queijo" ]

    [ {}, { list: "mine" }, { owner: "eu" }, { owner: "EU" }, { owner: "voce" }, { owner: people(:voce) } ].zip(titles).each do |given, title|
      task = acting_as(:owner) { Task.open(title:, **given) }

      assert_equal [ "mine", people(:voce) ], [ task.list, task.owner ], given.inspect
    end
  end

  # test_brain.py::MineIsAlwaysTheBrainOwnerTests::test_mine_with_someone_else_is_refused_and_someone_else_defaults_to_waiting.
  test "puts a task for another person, with no list given, on waiting" do
    task = acting_as(:owner) { Task.open(title: "Mandar o orçamento", owner: "caio-demo") }

    assert_equal [ "waiting", people(:caio_demo) ], [ task.list, task.owner ]
  end

  test "refuses mine for another person" do
    error = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { Task.open(title: "Mandar o orçamento", owner: "caio-demo", list: "mine") }
    end

    assert_equal "list", error.details[:field]
    assert_equal "task_opened: lista mine é sua (voce), mas o dono é caio-demo — o que outra pessoa deve a você é lista waiting",
      error.message
    assert_empty Task.where(title: "Mandar o orçamento")
  end

  test "keeps mine for the owner even past the domain method" do
    task = tasks(:forno)
    task.owner = people(:marina_demo)

    assert_not task.valid?
    assert task.errors.of_kind?(:list, :mine_is_the_owner)
  end

  test "accepts watching for another person" do
    task = acting_as(:owner) { Task.open(title: "Ver a guia do DAS", owner: "sonia-demo", list: "watching") }

    assert_equal [ "watching", people(:sonia_demo) ], [ task.list, task.owner ]
    assert_empty task.list_warnings
  end

  # L-21 and R01-58: the invariant is one-directional; the owner may wait on or watch his own task, with a warning.
  test "accepts waiting or watching owned by the owner, with a warning" do
    { "waiting" => "Esperar o fermento", "watching" => "Acompanhar a entrega do leite" }.each do |list, title|
      task = acting_as(:owner) { Task.open(title:, list:) }

      assert_equal [ list, people(:voce) ], [ task.list, task.owner ]
      assert_equal [ "#{list} com você como dono — confira se não é da lista mine" ], task.list_warnings
      assert_equal task.list_warnings, task.events.sole.particulars["warnings"]
    end
  end

  test "refuses a list outside mine, waiting and watching" do
    [ "minha", "Mine", "" ].each do |list|
      assert_raises(ActiveRecord::RecordInvalid, list.inspect) { acting_as(:owner) { Task.open(title: "Pesar", list:) } }
    end
  end

  # test_brain.py::MineIsAlwaysTheBrainOwnerTests::test_updating_the_list_to_mine_fills_the_owner_and_handing_off_needs_waiting.
  test "fills the owner when a task moves to mine" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) { task.edit(list: "mine") }

    assert_equal [ "mine", people(:voce) ], [ task.list, task.owner ]
    assert_equal({ "list" => "waiting", "owner" => "caio-demo" }, task.events.sole.particulars["before"])
  end

  test "refuses moving to mine with another person" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:orcamento_forno).edit(list: "mine", owner: "caio-demo") } }

    assert_equal "task_updated: lista mine é sua (voce), mas o dono é caio-demo — o que outra pessoa deve a você é lista waiting",
      error.message
  end

  test "refuses handing a mine task to someone else without changing the list" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:forno).edit(owner: "heitor-demo") } }

    assert_equal "task_updated: TASK-0901 está na lista mine (sua); para dar a heitor-demo mude a lista junto, para waiting",
      error.message
    assert_equal people(:voce), tasks(:forno).reload.owner
  end

  test "hands a mine task to someone else with the list" do
    task = tasks(:forno)
    acting_as(:owner) { task.edit(owner: "heitor-demo", list: "waiting") }

    assert_equal [ "waiting", people(:heitor_demo) ], [ task.list, task.owner ]
  end

  test "moves a mine task to waiting without a new owner, with a warning" do
    task = tasks(:forno)
    acting_as(:owner) { task.edit(list: "waiting") }

    assert_equal [ "waiting", people(:voce) ], [ task.list, task.owner ]
    assert_equal [ "waiting com você como dono — confira se não é da lista mine" ], task.events.sole.particulars["warnings"]
  end

  # test_brain.py::MineIsAlwaysTheBrainOwnerTests::test_cli_accepts_eu_in_owner_and_people.
  test "takes eu as the owner in the owner and in the people" do
    task = acting_as(:owner) { Task.open(title: "Provar o panetone", owner: "marina-demo", people: [ "eu" ]) }
    acting_as(:owner) { task.edit(owner: "Eu", list: "mine") }

    assert_equal [ people(:voce) ], task.people.to_a
    assert_equal people(:voce), task.owner
  end
end

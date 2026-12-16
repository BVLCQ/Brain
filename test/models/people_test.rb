require "test_helper"

# Pessoas and a person's page (Brain 2's model._people): what each one owes the owner and what he owes them, the
# decisions made together, the documents that cite them, their projects and the last time they met.
class PeopleTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "answers each person with Brain 2's keys" do
    assert_equal %i[ id name aliases role relation email is_owner last_interaction owes_me i_owe decisions artifacts projects mentions ],
      People.new.rows.first.to_h.keys
  end

  test "sorts people by their last interaction, then by how often documents cite them" do
    rows = People.new.rows

    assert_equal %w[ marina-demo caio-demo ], rows.first(2).map(&:id)
    assert_equal %w[ heitor-demo sonia-demo voce ], rows.drop(2).map(&:id).sort
  end

  test "reads what someone owes, what the owner owes them and what they decided together" do
    baker, supplier, watcher = %w[ marina-demo caio-demo sonia-demo ].map { People.new.find(it) }

    assert_equal [ [], %w[ TASK-0908 ], %w[ DEC-0901 ], %w[ PROJ-91 PROJ-92 ], 2 ], baker.to_h.values_at(:owes_me, :i_owe, :decisions, :projects, :mentions)
    assert_equal [ %w[ TASK-0903 ], %w[ DEC-0902 ], %w[ PROJ-91 ] ], supplier.to_h.values_at(:owes_me, :decisions, :projects)
    # Brain 2 counts what someone is only watched on as owed too.
    assert_equal %w[ TASK-0904 ], watcher.owes_me
  end

  test "takes the last meeting as the last interaction, and any document when there was no meeting" do
    assert_equal({ date: Date.new(2026, 12, 10), title: "Reunião da obra", artifact: "SRC-0901" }, People.new.find("marina-demo").last_interaction)

    artifacts(:obra).update!(kind: "documento", occurred_on: Date.new(2026, 12, 1))
    assert_equal "SRC-0903", People.new.find("marina-demo").last_interaction[:artifact]
  end

  test "never says the owner owes himself, and lists his decisions newest first" do
    owner = People.new.find("voce")

    assert_equal [ true, [], %w[ DEC-0902 DEC-0903 DEC-0901 ], nil ], owner.to_h.values_at(:is_owner, :owes_me, :decisions, :last_interaction)
  end

  test "gives a person's page the lines of what is owed, with its age" do
    page = Person::Page.new("caio-demo")

    assert_equal [ [ "TASK-0903", "Receber o orçamento do forno novo", 4, "PROJ-91" ] ], page.owes_me.map { it.to_h.values_at(:id, :title, :aging_days, :project) }
    assert_equal [ [ "DEC-0902", "Usar um forno misto, a lenha e a gás", Date.new(2026, 12, 10) ] ], page.decisions.map { it.to_h.values_at(:id, :title, :date) }
    assert_equal "Caio-demo", page.person.name
    assert_equal [], Person::Page.new("caio-demo").i_owe
  end

  test "groups everyone but the owner by relation, whoever owes the owner something first in each group" do
    assert_equal [ [ :partners, %w[ marina-demo ] ], [ :team, %w[ heitor-demo ] ], [ :others, %w[ caio-demo sonia-demo ] ] ],
      People.new.groups.map { [ it.key, it.rows.map(&:id) ] }

    people(:caio_demo).update!(relation: "Fornecedor de fornos")
    people(:heitor_demo).update!(relation: "par")
    acting_as(:owner) { Task.open(title: "Mandar o balanço", owner: "sonia-demo", list: "waiting") }

    assert_equal [ [ :partners, %w[ marina-demo ] ], [ :team, %w[ heitor-demo ] ], [ :suppliers, %w[ caio-demo ] ], [ :others, %w[ sonia-demo ] ] ],
      People.new.groups.map { [ it.key, it.rows.map(&:id) ] }
  end

  test "puts whoever owes more first in a group, keeping the last met first among equals" do
    people(:sonia_demo).update!(relation: "externo")
    acting_as(:owner) { Task.open(title: "Mandar o balanço", owner: "sonia-demo", list: "waiting") }

    assert_equal %w[ sonia-demo caio-demo ], People.new.groups.find { it.key == :others }.rows.map(&:id)
  end

  test "has no group when only the owner is there" do
    Person.where(owner: false).find_each { it.update!(merged_into: people(:voce)) }

    assert_empty People.new.groups
  end

  test "reads the same people for every presence" do
    rows = PRESENCE_CASES.keys.map { |who| acting_as(who) { People.new.rows.map(&:to_h) } }

    assert_equal 1, rows.uniq.size
  end
end

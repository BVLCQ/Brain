require "test_helper"

# Pessoas and a person's page (Brain 2's model._people): what each one owes the owner and what he owes them, the
# decisions made together, the documents that cite them, their projects and the last time they met.
class PeopleTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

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

  test "reads one person alone as among everyone" do
    People.new.rows.each { assert_equal it, People.new(only: people(it.id.underscore.to_sym)).find(it.id) }

    assert_raises(ActiveRecord::RecordNotFound) { People.new(only: people(:marina_demo)).find("caio-demo") }
  end

  test "lists the last documents that cite someone, counts them all, and takes the meeting among them however old" do
    30.times { |number| cite(:sonia_demo, "Balancete #{number}", kind: "documento", on: Date.new(2026, 11, 1) + number, projects: %w[ PROJ-92 ]) }
    cite(:sonia_demo, "Fechamento", kind: "reuniao", on: Date.new(2026, 1, 5), projects: %w[ PROJ-91 ])
    row = People.new.find("sonia-demo")

    assert_equal [ 31, 25, { title: "Fechamento", date: Date.new(2026, 1, 5) } ], [ row.mentions, row.artifacts.size, row.last_interaction.slice(:title, :date) ]
    assert_equal Artifact.where(title: "Balancete 29").first.original.code, row.artifacts.first
    assert_equal %w[ PROJ-91 PROJ-92 ], row.projects & %w[ PROJ-91 PROJ-92 ]
  end

  test "owes someone only the owner's open tasks that involve them" do
    open, closed, theirs = [ [ :voce, "aberta", "mine" ], [ :voce, "descartada", "mine" ], [ :heitor_demo, "aberta", "watching" ] ].map do |owner, status, list|
      Task.create!(title: "Provar o panetone", owner: people(owner), status:, list:, opened_on: Current.today).tap { it.involvements.create!(person: people(:sonia_demo)) }
    end

    assert_equal [ open.code ], People.new.find("sonia-demo").i_owe, "#{closed.code} is dropped and #{theirs.code} is not the owner's"
  end

  test "keeps the documents of one day in the order they were written, whatever their codes" do
    codes = [ 9, 3, 6 ].map { |number| cite(:sonia_demo, "Nota #{number}", kind: "documento", on: Date.new(2026, 12, 1), code: "SRC-770#{number}") }
    row = People.new.find("sonia-demo")

    assert_equal codes, row.artifacts
    assert_equal codes.first, row.last_interaction[:artifact]
  end

  # A person's page and the agent's read of them: what the others have is not read (P10-04).
  test "reads no more rows for one person when the others have more" do
    accountant = people(:sonia_demo)
    read = -> { rows_in { People.new(only: accountant).rows } }
    before = read.call
    20.times do |number|
      Task.create!(title: "Separar #{number}", owner: people(:caio_demo), list: "waiting", project: projects(:reforma), opened_on: Current.today)
      cite(:caio_demo, "Planta #{number}", kind: "documento", on: Current.today)
    end

    assert_equal before, read.call
  end

  # Pessoas counts everyone's documents and closed tasks in the database: they come back as a number, not one by one.
  test "reads no more rows of everyone when they have more behind them" do
    30.times { cite(:caio_demo, "Planta #{it}", kind: "documento", on: Date.new(2026, 11, 1) + it, projects: %w[ PROJ-91 ]) }
    before = rows_in { People.new.rows }
    30.times { cite(:caio_demo, "Medida #{it}", kind: "documento", on: Date.new(2026, 11, 1) + it, projects: %w[ PROJ-91 ]) }
    30.times { Task.create!(title: "Pintar #{it}", status: "descartada", owner: people(:caio_demo), list: "waiting", project: projects(:reforma), opened_on: Current.today) }

    assert_equal before, rows_in { People.new.rows }
  end

  private
    def cite(person, title, kind:, on:, projects: [], code: nil)
      @cited = @cited.to_i + 1
      code ||= format("SRC-7%03d", @cited)
      Original.insert!({ code:, kind: "documents", status: "processed", sha256: Digest::SHA256.hexdigest(code), captured_at: Time.current })
      original = Original.find_by!(code:)
      Artifact.create!(original:, title:, kind:, occurred_on: on, project_codes: projects).artifact_people.create!(person: people(person))
      code
    end
end

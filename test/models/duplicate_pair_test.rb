require "test_helper"

# A row is a pair judged different; the pairs not judged yet are scored on demand for the review queue (Brain 2's
# dupes.pairs and `action dupes`).
class DuplicatePairTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "needs another task and one judgement per pair and direction, and no reason" do
    pair = duplicate_pairs(:encomenda_not_orcamento)

    assert DuplicatePair.new(task: tasks(:forno), other: tasks(:das), reason: "").save
    assert_not DuplicatePair.new(task: tasks(:forno), other: tasks(:forno), reason: "x").valid?
    assert_not DuplicatePair.new(task: pair.task, other: pair.other, reason: "de novo").valid?
    assert DuplicatePair.new(task: pair.other, other: pair.task, reason: "do outro lado").valid?
  end

  test "refuses a pair of a task with itself in the database too" do
    assert_raises(ActiveRecord::StatementInvalid) do
      DuplicatePair.new(task: tasks(:forno), other: tasks(:forno), reason: "x").save!(validate: false)
    end
  end

  test "finds nothing to judge among the bakery's tasks" do
    assert_empty DuplicatePair.unjudged
  end

  # test_scan_not_dup_and_merge_through_proposal: pairs of open tasks from 0.3, best first, never a judged one.
  test "scores the open pairs not judged yet, best first" do
    acting_as(:owner) do
      Task.open(title: "Limpar o forno a lenha")
      Task.open(title: "Instalar o forno novo")
    end

    pairs = DuplicatePair.unjudged
    codes = pairs.map { [ it.task.code, it.other.code ] }

    assert pairs.none?(&:persisted?)
    assert_equal [ %w[ TASK-0001 TASK-0901 ], %w[ TASK-0002 TASK-0902 ] ], codes & [ %w[ TASK-0001 TASK-0901 ], %w[ TASK-0002 TASK-0902 ] ]
    assert_equal pairs.sort_by { [ -it.score, it.task.code, it.other.code ] }, pairs
    assert pairs.all? { it.score >= Task::Similarity::CANDIDATE }
    assert_equal [ "título: forno, lenha" ], pairs.find { it.task.code == "TASK-0001" && it.other.code == "TASK-0901" }.why
    assert_not_includes codes, %w[ TASK-0902 TASK-0903 ]
  end

  test "leaves out the pairs judged either way round, and closed tasks" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    assert_includes DuplicatePair.unjudged.map { it.task.code }, "TASK-0001"

    acting_as(:owner) { tasks(:forno).not_duplicate("TASK-0001", reason: "limpar não é conferir") }
    assert_empty DuplicatePair.unjudged

    acting_as(:owner) { tasks(:forno).retract_not_duplicate("TASK-0001") }
    acting_as(:owner) { tasks(:forno).close(how: "conferido") }
    assert_empty DuplicatePair.unjudged
  end

  test "keeps the threshold it is given" do
    assert_equal [ %w[ TASK-0901 TASK-0904 ], %w[ TASK-0901 TASK-0902 ] ],
      DuplicatePair.unjudged(threshold: 0.14).map { [ it.task.code, it.other.code ] }
  end

  # Every page asks (Revisão's badge), and nothing tells the scan that a task changed: it reads what it compares each time.
  test "compares the tasks again only when something it compares is another" do
    forno, other = tasks(:forno), tasks(:das)
    changes = {
      "a title" => -> { forno.update_columns(title: "Conferir o moinho") },
      "a closed task's title" => -> { Task.where.not(status: Task::OPEN_STATUSES).first.update_columns(title: "Outro nome") },
      "a link" => -> { forno.update_columns(link: "https://example.com/forno") },
      "a project" => -> { forno.update_columns(project_id: Project.where.not(id: forno.project_id).first.id) },
      "a project's code" => -> { Project.where(id: forno.project_id).update_all(code: "PROJ-77") },
      "a person" => -> { other.involvements.insert!({ person_id: people(:caio_demo).id }) },
      "a person's slug" => -> { people(:caio_demo).update_columns(slug: "empreiteiro") },
      "one less open" => -> { other.update_columns(status: "descartada") },
      "one more open" => -> { other.update_columns(status: "aberta") }
    }

    changes.each do |what, change|
      before = scan
      assert_same before, scan, what
      change.call
      assert_not_same before, scan, "the scan did not see #{what}"
    end
  end

  test "says why in the language it is asked in, whatever it answered before" do
    task = acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    portuguese = scan
    english = I18n.with_locale(:en) { scan }

    assert_equal [ "título: forno, lenha" ], portuguese.find { it.first == tasks(:forno).id || it.second == tasks(:forno).id }.last, task.code
    assert_not_same portuguese, english
    assert_equal portuguese, scan
  end

  test "loads no task it does not answer with, however many there are" do
    loaded = [ 5, 15 ].map do |count|
      count.times { |number| Task.create!(title: distinct_word((count * 100) + number), owner: people(:voce), list: "mine", opened_on: Current.today) }
      tasks_loaded { assert_empty DuplicatePair.unjudged }
    end

    assert_equal [ 0, 0 ], loaded
  end

  private
    # A title of one stem no other title has.
    def distinct_word(number) = "x#{number.to_s(26).tr("0-9a-p", "a-z").rjust(4, "a")}"

    def scan = DuplicatePair::Scan.found(threshold: Task::Similarity::CANDIDATE)

    def tasks_loaded(&)
      count = 0
      ActiveSupport::Notifications.subscribed(->(*, payload) { count += payload[:record_count] if payload[:class_name] == "Task" }, "instantiation.active_record", &)
      count
    end
end

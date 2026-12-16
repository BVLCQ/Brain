require "test_helper"

# Conquistas, one week at a time (K-03; the owner's pick D of `conquistas`): the week of the newest win unless the
# owner asks for another, its wins with their project, and the deliverables done, the owner's closed tasks and the
# decisions of the same week.
class Win::PageTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "opens on the week of the newest win" do
    page = Win::Page.new

    assert_equal [ Date.new(2026, 12, 7), "2026-W50" ], [ page.monday, page.key ]
    assert_equal %w[ WIN-0902 WIN-0901 ], page.wins.map(&:code)
  end

  test "opens on this week when there is no win yet" do
    Win.delete_all

    assert_equal Date.new(2026, 12, 14), Win::Page.new.monday
  end

  test "opens the week the owner asks for, never one after this week" do
    assert_equal Date.new(2026, 11, 30), Win::Page.new(week: "2026-W49").monday
    assert_equal Date.new(2026, 12, 14), Win::Page.new(week: "2027-W10").monday
    assert_equal Date.new(2026, 12, 7), Win::Page.new(week: "semana-que-vem").monday
    assert_equal Date.new(2026, 12, 7), Win::Page.new(week: "2026-W99").monday
  end

  test "opens a win's own week, the win marked" do
    acting_as(:owner) { Win.record(title: "Forno antigo vendido", occurred_on: Date.new(2026, 11, 3)) }
    page = Win::Page.new(win: Win.find_by_code!("WIN-0001"))

    assert_equal [ Date.new(2026, 11, 2), "WIN-0001" ], [ page.monday, page.marked ]
  end

  test "walks to the week before and after, and no further than this week" do
    page = Win::Page.new

    assert_equal [ "2026-W49", "2026-W51" ], [ page.previous_key, page.next_key ]
    assert_nil Win::Page.new(week: "2026-W51").next_key
    assert Win::Page.new(week: "2026-W51").current?
    assert Win::Page.new(week: "2026-W50").last_week?
  end

  test "lists the week's deliverables done, the owner's closed tasks and the decisions" do
    page = Win::Page.new

    assert_equal [ %w[ PROJ-92.1 ], %w[ TASK-0906 ], %w[ DEC-0902 DEC-0903 ] ],
      [ page.deliverables.map(&:code), page.closed.map(&:code), page.decisions.map(&:code) ]
    assert_empty Win::Page.new(week: "2026-W46").wins
  end

  test "names each win's project, through its task or deliverable" do
    acting_as(:owner) do
      Win.record(title: "Forno novo encomendado", ref: "TASK-0902")
      Win.record(title: "Receitas aprovadas", ref: "PROJ-92.1")
    end
    page = Win::Page.new(week: "2026-W51")

    assert_equal [ [ "WIN-0002", "PROJ-92" ], [ "WIN-0001", "PROJ-91" ] ], page.wins.map { [ it.code, it.project&.code ] }
  end

  test "counts the last 30 days" do
    assert_equal [ 4, 1 ], Win::Page.new.then { [ it.last_30d, it.closed_30d ] }
  end

  test "reads a week in the same number of queries however many wins it has" do
    record_wins = -> { acting_as(:owner) { [ "TASK-0902", "PROJ-92.1", "PROJ-91" ].each { Win.record(title: "Feito: #{it}", ref: it) } } }
    read_week = -> { queries_in { Win::Page.new(week: "2026-W51").then { [ it.wins.map(&:project), it.deliverables, it.closed, it.decisions ] } } }

    record_wins.call
    before = read_week.call
    record_wins.call

    assert_equal before, read_week.call
  end
end

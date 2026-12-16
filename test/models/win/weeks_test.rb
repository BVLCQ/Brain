require "test_helper"

# Conquistas by week (Brain 2's model._wins): eight ISO weeks, newest first, with the wins, the deliverables done, the
# owner's closed tasks and the decisions of each, and the counts of the last 30 days.
class Win::WeeksTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "lists eight ISO weeks, newest first, labelled as Brain 2 does" do
    weeks = Win::Weeks.new.weeks

    assert_equal 8, weeks.size
    assert_equal %w[ 2026-W51 2026-W50 2026-W49 2026-W48 2026-W47 2026-W46 2026-W45 2026-W44 ], weeks.map(&:key)
    assert_equal [ "semana 51 · 14/12–20/12", "semana 48 · 23/11–29/11" ], weeks.values_at(0, 3).map(&:label)
  end

  test "puts each win, deliverable done, closed task and decision in its week" do
    last_week, two_weeks_ago = Win::Weeks.new.weeks.values_at(1, 2)

    assert_equal [ %w[ WIN-0902 WIN-0901 ], %w[ PROJ-92.1 ], %w[ TASK-0906 ], %w[ DEC-0902 DEC-0903 ] ],
      last_week.to_h.values_at(:deliveries, :deliverables, :closed, :decisions)
    assert_equal [ [], %w[ PROJ-91.1 ], [], %w[ DEC-0901 ] ], two_weeks_ago.to_h.values_at(:deliveries, :deliverables, :closed, :decisions)
  end

  test "counts the wins and deliverables done, and the owner's tasks closed, in the last 30 days" do
    acting_as(:owner) do
      Win.record(title: "Forno antigo vendido", occurred_on: Date.new(2026, 11, 14))
      Win.record(title: "Balcão pintado", occurred_on: Date.new(2026, 11, 13))
    end
    weeks = Win::Weeks.new

    assert_equal [ 5, 1 ], [ weeks.last_30d, weeks.closed_30d ]
  end

  # A fresh install opens Conquistas before the owner's record exists (spec/08 §4): no closed task is his yet.
  test "counts no closed task of the owner's before the owner's record exists" do
    Person.where(owner: true).update_all(owner: false)
    weeks = Win::Weeks.new

    assert_equal [ [], 0 ], [ weeks.weeks.second.closed, weeks.closed_30d ]
    assert_empty weeks.records(weeks.weeks.second).closed
  end

  test "ends at the week asked for, with the records of each week" do
    weeks = Win::Weeks.new(through: Date.new(2026, 12, 9), count: 2)
    last_week = weeks.weeks.first

    assert_equal %w[ 2026-W50 2026-W49 ], weeks.weeks.map(&:key)
    assert_equal [ %w[ WIN-0902 WIN-0901 ], %w[ PROJ-92.1 ], %w[ TASK-0906 ], %w[ DEC-0902 DEC-0903 ] ],
      weeks.records(last_week).to_h.values_at(:wins, :deliverables, :closed, :decisions).map { it.map(&:code) }
  end

  test "crosses the year boundary by ISO week" do
    travel_to Time.utc(2027, 1, 4, 15)
    acting_as(:owner) do
      Win.record(title: "Ceia de Ano Novo entregue", occurred_on: Date.new(2026, 12, 31))
      Win.record(title: "Vitrine de Reis montada", occurred_on: Date.new(2027, 1, 2))
    end
    weeks = Win::Weeks.new.weeks

    assert_equal %w[ 2027-W01 2026-W53 2026-W52 ], weeks.first(3).map(&:key)
    assert_equal [ "semana 1 · 04/01–10/01", "semana 53 · 28/12–03/01" ], weeks.first(2).map(&:label)
    assert_equal %w[ WIN-0002 WIN-0001 ], weeks.second.deliveries
  end
end

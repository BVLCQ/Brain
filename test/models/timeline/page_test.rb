require "test_helper"

# Linha do tempo's filters (K-03; the owner's pick D of `linha`, with his change): kind, then project, then person,
# each listing only the options that still have an item under the filters above it, with how many items choosing it
# shows. A choice left with no item (a filter above changed, or an old address) falls away by itself.
class Timeline::PageTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "groups what happened by day, newest first" do
    days = Timeline::Page.new.days

    assert_equal [ Date.new(2026, 12, 12), Date.new(2026, 12, 10), Date.new(2026, 12, 9) ], days.first(3).map(&:first)
    assert_equal %w[ SRC-0901 DEC-0902 ], days.second.last.map(&:id)
  end

  test "offers each kind with how many items it has" do
    kinds = Timeline::Page.new.facet(:kind)

    assert_equal [ [ nil, 9 ], [ "task_closed", 1 ], [ "decision", 3 ], [ "win", 2 ], [ "deliverable", 2 ], [ "meeting", 1 ] ],
      kinds.options.map { [ it.value, it.count ] }
    assert_equal [ true, false ], kinds.options.values_at(0, 1).map(&:selected)
  end

  test "hides the people with no item in the timeline" do
    people = Timeline::Page.new.facet(:person).options.map { [ it.value, it.label, it.count ] }

    assert_equal [ [ nil, nil, 9 ], [ "voce", "Você (demo)", 4 ], [ "caio-demo", "Caio-demo", 2 ], [ "heitor-demo", "Heitor-demo", 1 ],
      [ "marina-demo", "Marina-demo", 2 ] ], people
    assert_not_includes people.map(&:first), "sonia-demo"
  end

  test "lists in each filter only the options the filters above leave an item for" do
    page = Timeline::Page.new(kind: "meeting")

    assert_equal %w[ SRC-0901 ], page.items.map(&:id)
    assert_equal [ nil, "PROJ-91" ], page.facet(:project).options.map(&:value)
    assert_equal [ nil, "caio-demo", "marina-demo" ], page.facet(:person).options.map(&:value)
  end

  test "says how many items each option shows once chosen, dropping the choices below it that are left with none" do
    page = Timeline::Page.new(person: "heitor-demo")
    decision, meeting = page.facet(:kind).options.values_at(2, 5)

    assert_equal [ "decision", 1, { kind: "decision", person: "heitor-demo" } ], [ decision.value, decision.count, decision.filters ]
    assert_equal [ "meeting", 1, { kind: "meeting" } ], [ meeting.value, meeting.count, meeting.filters ]
  end

  test "drops a choice with no item under the filters above it" do
    page = Timeline::Page.new(kind: "decision", project: "PROJ-91", person: "sonia-demo")

    assert_equal({ kind: "decision" }, page.filters)
    assert_equal 3, page.items.size
    assert_empty page.facet(:project).options.drop(1)
  end

  test "ignores what is no kind, project or person" do
    page = Timeline::Page.new(kind: "<script>", project: "PROJ-", person: "ninguem-demo")

    assert_equal({}, page.filters)
    assert_not page.filtered?
    assert_equal 9, page.items.size
  end

  test "reads the page in the same number of queries however many items there are" do
    record = -> do
      acting_as(:owner) do
        Decision.make(title: "Panetone só por encomenda", decided_by: [ "eu", "marina-demo" ], project: "PROJ-92")
        [ "TASK-0902", "PROJ-92.1", "PROJ-91" ].each { Win.record(title: "Feito: #{it}", ref: it) }
      end
    end
    read = -> { queries_in { Timeline::Page.new(kind: "decision").then { [ it.days, it.facets ] } } }

    record.call
    before = read.call
    record.call

    assert_equal before, read.call
  end
end

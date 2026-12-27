require "test_helper"

# A focus plan's life (spec/06 §3, spec/02 §7): worked out by the model, one proposed at a time, moved by the owner's hand
# alone (P-12), every change an event with its undo, for every presence. The clock is on Monday 14 December 2026 at noon, with
# a night shift ahead.
class Focus::PlanTest < ActiveSupport::TestCase
  include TaskTestHelper

  setup do
    acting_as(:owner) { extensions(:focus).turn_on }
    Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
  end

  test "plans the owner's tasks that have a due date and an effort, and keeps what it was worked out from" do
    plan = make

    assert_equal [ [ "TASK-0908", "22:00", "23:30" ], [ "TASK-0908", "08:00", "08:30" ], [ "TASK-0901", "08:45", "10:15" ] ], shown(plan)
    assert_equal [ "FOCUS-0001", "proposto", Date.new(2026, 12, 14), Date.new(2026, 12, 20), "America/Sao_Paulo" ], plan.then { [ it.code, it.status, it.starts_on, it.ends_on, it.zone ] }
    assert_equal({ "TASK-0901" => [ "2026-12-18", 90 ], "TASK-0908" => [ "2026-12-12", 120 ] }, plan.basis["tasks"])
    assert_equal [ "focus_planned", "sistema", "owner" ], plan.events.sole.then { [ it.action, it.prov, it.presence ] }
  end

  test "leaves out a task that is done, waits, is blocked, put off, merged, or somebody else's" do
    reasons = { "fechada" => -> { it.close(how: "feito") }, "descartada" => -> { it.drop(reason: "não precisa") }, "esperando" => -> { it.edit(status: "aguardando") }, "depois" => -> { it.park },
      "de outra pessoa" => -> { it.edit(owner: "marina-demo", list: "waiting") }, "bloqueada" => -> { it.add_blocker("TASK-0902") }, "unida" => -> { it.update_columns(status: "descartada", duplicate_of_id: tasks(:cardapio).id) } }

    reasons.each do |name, act|
      ApplicationRecord.transaction(requires_new: true) do
        acting_as(:owner) { act.call(Task.find_by!(code: "TASK-0901")) }
        assert_equal %w[ TASK-0908 ], make.blocks.map(&:task).uniq, name
        raise ActiveRecord::Rollback
      end
    end
  end

  test "keeps the plan when nothing is different, and records nothing" do
    plan = make

    assert_no_difference [ -> { Focus::Plan.count }, -> { Event.count } ] do
      assert_equal plan, make
    end
  end

  test "takes the place of the plan before it, and gives it back with Desfazer, again and again" do
    first = make
    tasks(:forno).update!(effort_minutes: 30)
    second = make

    assert_equal [ "substituido", "proposto", first ], [ first.reload.status, second.status, second.previous ]
    undo second
    assert_equal [ "proposto", "retirado" ], [ first.reload.status, second.reload.status ]
    undo second
    assert_equal [ "substituido", "proposto" ], [ first.reload.status, second.reload.status ]
    undo second
    undo first
    assert_nil Focus::Plan.proposed
  end

  test "counts the focus of today that is behind him, however many times he asks again, and starts the next day anew" do
    tasks(:forno).update!(effort_minutes: 600, due_on: "2026-12-16")
    Shift.create!(weekday: 1, start_time: "12:00", end_time: "20:00")
    monday = ->(plan) { plan.blocks.select { it.starts_at.in_time_zone(Current.zone).day == 14 }.sum(&:minutes) }
    assert_equal 180, monday.call(make)

    travel 1.hour
    assert_equal 120, monday.call(second = make)
    assert_equal second, make, "the hour behind him is no change"
    travel 1.hour
    assert_operator monday.call(make), :<=, 75

    travel_to Time.utc(2026, 12, 15, 10)
    assert_equal [ 180, [] ], make.then { |plan| [ plan.blocks.select { it.starts_at.in_time_zone(Current.zone).day == 15 }.sum(&:minutes), plan.basis["done"] ] }
  end

  test "is not out of date for the same commitments in another order" do
    events = [ { summary: "Entrega", start: "2026-12-15T10:30", end: "2026-12-15T11:00" }, { summary: "Fiscal", start: "2026-12-15T10:30", end: "2026-12-15T11:30" } ]
    read_agenda(*events)
    plan = make
    read_agenda(*events.reverse)

    assert_empty plan.changes
  end

  test "refuses to bring back a plan once another took its turn" do
    first = make
    undo first
    tasks(:forno).update!(effort_minutes: 30)
    make

    assert_match "mais novo que FOCUS-0001", assert_raises(Brain::Error::Validation) { undo first }.message
  end

  test "keeps one proposed plan, whatever two writers do at once" do
    make
    other = Focus::Plan.new(starts_on: Date.current, ends_on: Date.current, zone: "UTC", code: "FOCUS-0009")

    assert_raises(ActiveRecord::RecordNotUnique) { other.save! }
  end

  test "owns the FOCUS- codes, an old F- one included, and without the extension neither is a code" do
    assert_not Codes::WIDTHS.key?("FOCUS")
    assert_equal %w[ FOCUS-0007 FOCUS-0007 ], [ Codes.parse("f-7"), Codes.parse("focus-0007") ]

    official, Brain::Extensions.registry = Brain::Extensions.registry, Brain::Extensions::Registry.new
    assert_equal [ nil, nil, "TASK-0007" ], [ "f-7", "FOCUS-7", "a-7" ].map { Codes.parse(it) }
  ensure
    Brain::Extensions.registry = official if official
  end

  # -- the owner's hand -----------------------------------------------------------------------------------------------------

  test "moves a block, keeps its number, gives the plan another digest, and puts it back with Desfazer" do
    plan = make
    seal, blocks = plan.digest, plan[:blocks]
    move plan, 3, "2026-12-15 11:00", "2026-12-15 12:00"

    assert_equal [ [ "TASK-0901", "11:00", "12:00" ], true ], [ shown(plan).last, plan.blocks.last.moved ]
    assert_not_equal seal, plan.digest
    assert_equal "focus_rearranged", plan.events.last.action
    undo plan
    assert_equal [ seal, blocks ], plan.reload.then { [ it.digest, it[:blocks] ] }
  end

  test "takes a block out, says so, and puts it back with Desfazer" do
    plan = make
    acting_as(:owner) { plan.take_out(3, seal: plan.digest) }

    assert_equal [ 1, 2 ], plan.blocks.map(&:number)
    assert_includes plan.left_out, { "task" => "TASK-0901", "minutes" => 90, "reason" => "taken_out" }
    undo plan
    assert_equal [ 3, [] ], plan.reload.then { [ it.blocks.size, it.left_out ] }
  end

  test "refuses a block where the owner does not work, is busy, has another, or is past, and leaves the plan as it was" do
    read_agenda({ summary: "Entrega de farinha", start: "2026-12-15T10:30", end: "2026-12-15T11:00" })
    plan = make
    digest = plan.digest

    { [ "2026-12-15 13:00", "2026-12-15 14:00" ] => "fora dos seus turnos", [ "2026-12-15 11:30", "2026-12-15 12:15" ] => "fora dos seus turnos",
      [ "2026-12-15 10:15", "2026-12-15 10:45" ] => "Entrega de farinha", [ "2026-12-15 08:15", "2026-12-15 09:00" ] => "já há um bloco",
      [ "2026-12-14 08:00", "2026-12-14 09:00" ] => "já passou", [ "2026-12-22 08:00", "2026-12-22 09:00" ] => "de 14/12 a 20/12",
      [ "2026-12-15 11:10", "2026-12-15 11:40" ] => "15 em 15", [ "2026-12-15 11:30", "2026-12-15 11:30" ] => "pelo menos 15 minutos" }.each do |(from, to), reason|
      assert_match reason, assert_raises(Brain::Error::Validation, from) { move plan, 3, from, to }.message
    end
    assert_equal digest, plan.reload.digest
  end

  test "refuses a change made on a plan that changed since, and on one that is no longer the plan" do
    plan = make
    seal = plan.digest
    move plan, 3, "2026-12-15 11:00", "2026-12-15 12:00"

    assert_match "mudou desde", assert_raises(Brain::Error::Validation) { acting_as(:owner) { plan.take_out(3, seal:) } }.message
    make.then { assert_equal "substituido", plan.reload.status }
    assert_match "não é mais o plano", assert_raises(Brain::Error::Validation) { acting_as(:owner) { plan.take_out(3, seal: plan.digest) } }.message
  end

  # -- every presence -------------------------------------------------------------------------------------------------------

  test "lets an agent plan, and never over what the owner changed or undid" do
    plan = make(:agent)
    assert_equal [ "agent", "sistema" ], plan.events.sole.then { [ it.presence, it.prov ] }

    move plan, 3, "2026-12-15 11:00", "2026-12-15 12:00"
    tasks(:cardapio).update!(effort_minutes: 60)
    assert_raises(Brain::Error::GateRequired) { make(:agent) }
    assert_equal "FOCUS-0002", make(:relay).code

    undo Focus::Plan.proposed
    assert_raises(Brain::Error::GateRequired) { undo Focus::Plan.last, as: :agent }
  end

  # Each path that puts another plan in the place of the one he changed (D-11): a new plan, the undo of his plan (which
  # Desfazer refuses to everybody while his change stands), and the redo of one the agent had undone.
  HIS_HAND = {
    "a new plan" => ->(test) { test.make(:agent) && -> { Focus::Plan.make } },
    "the undo of the plan" => ->(test) { test.make(:agent) && -> { Focus::Plan.proposed.withdraw } },
    "the redo of the plan after it" => ->(test) {
      test.make(:agent)
      test.tasks(:cardapio).update!(effort_minutes: 45)
      second = test.make(:agent)
      test.undo(second, as: :agent)
      -> { second.events.order(:id).last.undo(prov: "observado", source: "SRC-0901") }
    }
  }.freeze

  HIS_HAND.each do |path, prepare|
    test "never lets an agent alone put another in the place of the plan he changed: #{path}" do
      replace = prepare.call(self)
      plan = Focus::Plan.proposed
      move plan, plan.blocks.last.number, "2026-12-15 11:00", "2026-12-15 11:45"
      tasks(:forno).update!(effort_minutes: 30)

      assert_match "o dono mudou com a mão", assert_raises(Brain::Error::GateRequired) { acting_as(:agent, &replace) }.message
      assert_equal [ plan, true ], Focus::Plan.proposed.then { [ it, it.changed_by_owner? ] }
      acting_as(:relay, &replace)
      assert_not_equal plan, Focus::Plan.proposed
    end
  end

  test "keeps his hand's plan from an agent only while its days last" do
    plan = make
    move plan, 3, "2026-12-15 11:00", "2026-12-15 12:00"
    travel_to Time.utc(2026, 12, 20, 15)
    assert_raises(Brain::Error::GateRequired) { make(:agent) }

    travel_to Time.utc(2026, 12, 21, 15)
    assert_equal [ plan, "FOCUS-0002" ], make(:agent).then { [ it.previous, it.code ] }
  end

  test "leaves the owner's hand to him: an agent alone meets his gate, relaying him passes" do
    plan = make(:agent)

    assert_raises(Brain::Error::GateRequired) { move plan, 3, "2026-12-15 11:00", "2026-12-15 12:00", as: :agent }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { plan.take_out(3, seal: plan.digest) } }
    assert move(plan, 3, "2026-12-15 11:00", "2026-12-15 12:00", as: :relay)
  end

  test "does nothing while nobody is there" do
    plan = make
    tasks(:forno).update!(effort_minutes: 30)

    assert_raises(Brain::Error::ForbiddenPresence) { make(:unattended) }
    assert_raises(Brain::Error::ForbiddenPresence) { move plan, 3, "2026-12-15 11:00", "2026-12-15 12:00", as: :unattended }
    assert_raises(Brain::Error::ForbiddenPresence) { undo plan, as: :unattended }
    assert_equal [ plan ], Focus::Plan.where.not(code: "FOCUS-0901").to_a
  end

  # -- a plan that is no longer true ----------------------------------------------------------------------------------------

  test "says what changed since: his tasks, his shifts, his calendar, the zone, or that its days are over" do
    read_agenda({ summary: "Logo passa", start: "2026-12-14T12:05", end: "2026-12-14T12:20" }, { summary: "Entrega", start: "2026-12-15T10:30", end: "2026-12-15T11:00" })
    plan = make
    assert_empty plan.changes

    travel 30.minutes
    assert_empty plan.changes, "time that goes by is no change"
    { "tasks" => -> { tasks(:forno).update!(due_on: "2026-12-16") }, "shifts" => -> { Shift.last.update!(end_time: "11:00") },
      "agenda" => -> { read_agenda({ summary: "Entrega", start: "2026-12-15T09:30", end: "2026-12-15T10:00" }) }, "zone" => -> { Current.zone = ActiveSupport::TimeZone["Pacific/Kiritimati"] } }.each do |change, act|
      ApplicationRecord.transaction(requires_new: true) do
        zone = Current.zone
        act.call
        assert_includes plan.changes, change
        Current.zone = zone
        raise ActiveRecord::Rollback
      end
    end
    travel_to Time.utc(2026, 12, 21, 15)
    assert_equal [ "over" ], plan.changes
  end

  test "is not out of date for a calendar read again with the same commitments" do
    read_agenda({ summary: "Entrega", start: "2026-12-15T10:30", end: "2026-12-15T11:00" })
    plan = make
    read_agenda({ summary: "Entrega de farinha", start: "2026-12-15T10:30", end: "2026-12-15T11:00" })

    assert_empty plan.changes
  end

  def make(presence = :owner) = acting_as(presence) { Focus::Plan.make }

  def undo(plan, as: :owner)
    acting_as(as) { plan.events.order(:id).last.undo(prov: "observado", source: "SRC-0901") }
    plan.reload
  end

  test "plans over the events of the plan it takes the place of, and never begins over the block that is going on" do
    first = make
    entries = Focus::Entry.ahead(first, Current.time).map(&:to_h)
    read_calendar(entries)
    second = make
    assert_equal shown(first), shown(second), "its own events are not in the way"

    travel_to Current.zone.parse("2026-12-15 08:10")
    assert_empty second.changes
    tasks(:forno).update!(effort_minutes: 60)
    assert_equal "08:45", shown(make).first.second, "the block of 08:00 goes on until 08:30"
  end

  private
    def read_calendar(entries)
      events = entries.map { { summary: it["title"], description: it["description"], start: { dateTime: it["start"] }, end: { dateTime: it["end"] } } }
      acting_as(:agent) { Original.snapshot(key: "gcal-semana", source: "gcal-semana", content: { events: }.to_json) }
    end

    def move(plan, number, from, to, as: :owner)
      acting_as(as) { plan.move(number, seal: plan.digest, starts_at: Current.zone.parse(from), ends_at: Current.zone.parse(to)) }
    end

    def shown(plan)
      plan.blocks.map { |block| [ block.task, *[ block.starts_at, block.ends_at ].map { it.in_time_zone(Current.zone).strftime("%H:%M") } ] }
    end

    def read_agenda(*events)
      acting_as(:agent) { Original.snapshot(key: "gcal-semana", content: { events: }.to_json, source: "gcal-semana") }
    end
end

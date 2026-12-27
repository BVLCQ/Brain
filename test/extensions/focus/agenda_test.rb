require "test_helper"

# What is busy, read from the calendar's last snapshots as the agent's connector writes them (docs/reports/google-connector.md):
# busy unless it says it is not, and never taken for free in silence.
class Focus::AgendaTest < ActiveSupport::TestCase
  Reading = Brain::Extensions::Sources::Reading

  test "takes an event for busy unless it is transparent, free or cancelled" do
    agenda = read(events: [ event("Entrega de farinha", 10), event("Aniversário", 11, transparency: "transparent"),
      event("Livre", 12, availability: "AVAILABILITY_FREE"), event("Degustação", 13, status: "cancelled"), event("Fiscal", 14, status: "tentative") ])

    assert_equal [ "Entrega de farinha", "Fiscal" ], agenda.busy(day, day + 1.day).map(&:title)
    assert_nil agenda.trouble
  end

  test "reads the forms a time comes in, each in its own zone, and a whole day" do
    agenda = read(items: [
      { summary: "Com fuso", start: { dateTime: "2026-12-14T10:00Z" }, end: { dateTime: "2026-12-14T11:00:00Z" } },
      { summary: "Fuso ao lado", start: { dateTime: "2026-12-14T10:00:00", timeZone: "America/New_York" }, end: { dateTime: "2026-12-14T11:00:00", timeZone: "America/New_York" } },
      { summary: "Sem fuso", start: "2026-12-14T15:00", end: "2026-12-14T16:00" },
      { summary: "Feira", start: { date: "2026-12-15" }, end: { date: "2026-12-17" } }
    ])

    assert_equal [ "Com fuso 14 07:00", "Fuso ao lado 14 12:00", "Sem fuso 14 15:00", "Feira 15 00:00" ], agenda.busy(day, day + 7.days).map { "#{it.title} #{it.starts_at.strftime("%d %H:%M")}" }
    assert_equal day + 3.days, agenda.busy(day, day + 7.days).last.ends_at
  end

  test "finds the list under the agent's header and inside a code fence" do
    list = { events: [ event("Entrega", 10) ] }.to_json

    [ "_pull: 2026-12-14 list_events\n#{list}", "Agenda da semana:\n\n```json\n#{list}\n```\n", JSON.parse(list)["events"].to_json ].each do |text|
      assert_equal 1, Focus::Agenda.new(now:, readings: [ reading(text) ]).busy(day, day + 1.day).size, text
    end
  end

  test "never takes a list that is not of events for an empty calendar" do
    [ "Fiscal na terça [1] e entrega na quarta", "- [ ] confirmar a entrega", "[ ]", "[1]", "Agenda: [ {} ]", { calendars: [] }.to_json, { calendars: [ { id: "forno" } ] }.to_json, { events: [ 1 ] }.to_json ].each do |text|
      assert_equal "unreadable", Focus::Agenda.new(now:, readings: [ reading(text) ]).trouble, text
    end
  end

  test "is free when he declined the invitation, and busy when somebody else did" do
    agenda = read(events: [ event("Recusado", 9, attendees: [ { email: "marina-demo@example.com", responseStatus: "accepted" }, { self: true, responseStatus: "declined" } ]),
      event("Aceito", 10, attendees: [ { email: "marina-demo@example.com", responseStatus: "declined" }, { self: true, responseStatus: "accepted" } ]), event("Sem lista", 11, attendees: "marina-demo") ])

    assert_equal [ "Aceito", "Sem lista" ], agenda.busy(day, day + 1.day).map(&:title)
    assert_equal 0, agenda.unread
  end

  test "counts as not read whole an event that repeats and came once, and one day of a repeated event as itself" do
    rule = [ "RRULE:FREQ=WEEKLY" ]
    agenda = read(events: [ { summary: "Feira", start: "2026-11-02T09:00", end: "2026-11-02T10:00", recurrence: rule }, event("Fiscal", 9, recurrenceData: { rule: "WEEKLY" }),
      event("Forno", 10, recurringEventId: "forno-1", recurrence: rule), event("Livre", 11, recurrence: rule, transparency: "transparent") ])

    assert_equal 2, agenda.unread
    assert_equal [ "Fiscal", "Forno" ], agenda.busy(day, day + 1.day).map(&:title), "the one day it came with is busy all the same"
  end

  test "puts the events in one order, whatever order they came in" do
    events = [ event("Longa", 10).merge(end: { dateTime: "2026-12-14T12:00:00-03:00" }), event("Curta", 10) ]

    [ events, events.reverse ].each { assert_equal %w[ Curta Longa ], read(events: it).busy(day, day + 1.day).map(&:title) }
  end

  test "says when there is no snapshot, when one cannot be read, and how many events came without a time" do
    assert_equal "none", Focus::Agenda.new(now:, readings: []).trouble
    [ "terça: visita do Caio-demo", "", nil, "{\"erro\": 1}" ].each { assert_equal "unreadable", Focus::Agenda.new(now:, readings: [ reading(it) ]).trouble, it.inspect }

    agenda = read(events: [ event("Entrega", 10), { summary: "Sem hora" }, { summary: "Torta", start: "amanhã", end: "depois" }, { summary: "Ao contrário", start: "2026-12-14T15:00", end: "2026-12-14T14:00" } ])
    assert_equal [ 1, 3 ], [ agenda.busy(day, day + 1.day).size, agenda.unread ]
    assert_equal [ nil, 0 ], read(events: []).then { [ it.trouble, it.unread ] }
  end

  test "is as old as its oldest reading, and knows the last day it has an event" do
    agenda = Focus::Agenda.new(now:, readings: [ reading({ events: [ event("Entrega", 10) ] }.to_json, at: now - 25.hours), reading({ events: [ event("Fiscal", 9) ] }.to_json, at: now) ])

    assert_equal [ now - 25.hours, true, Date.new(2026, 12, 14) ], [ agenda.read_at, agenda.old?, agenda.last_day ]
    assert_not read(events: []).old?
    assert_nil read(events: []).last_day
  end

  test "shows somebody else's title as one line with nothing hidden in it" do
    assert_equal "Reunião gpj.exe", read(events: [ event("Reunião\n\u202egpj.exe", 10) ]).busy(day, day + 1.day).sole.title
  end

  test "does not take Brain's own event for busy while it stands as Brain wrote it, and takes one he moved, renamed or unmarked" do
    plan_with day + 10.hours
    from, to = day + 10.hours, day + 11.hours
    description = "TASK-0901\n#{Brain::Extensions::Calendar.mark("FOCUS-0777", title: "Foco: Trocar a lâmpada", from:, to:)}"
    agenda = read(events: [ event("Foco: Trocar a lâmpada", 10, description:), event("Foco: Trocar a lâmpada", 12, description:), event("Foco: Trocar tudo", 10, description:), event("Foco: Trocar a lâmpada", 10) ])

    assert_equal [ [ "Foco: Trocar a lâmpada", 10 ], [ "Foco: Trocar tudo", 10 ], [ "Foco: Trocar a lâmpada", 12 ] ], agenda.busy(day, day + 1.day).map { [ it.title, it.starts_at.hour ] }.sort_by { [ it.last, it.first ] }
    assert_empty agenda.under_way
    assert_equal [ from ], Focus::Agenda.new(now: from + 5.minutes, readings: [ reading({ events: [ event("Foco: Trocar a lâmpada", 10, description:) ] }.to_json) ]).under_way.map(&:starts_at)
  end

  test "takes one he put something in for his, and busy" do
    plan_with day + 10.hours
    same = [ {}, { visibility: "private", reminders: { useDefault: true }, transparency: "opaque" } ]
    his = [ { attendees: [ { email: "marina-demo@example.com" } ] }, { location: "Sala 2" }, { hangoutLink: "https://meet.example.com/forno" }, { recurringEventId: "forno1" }, { colorId: "5" },
      { attachments: [ { title: "Receita" } ] }, { reminders: { useDefault: false } }, { visibility: "public" } ]

    { same => 0, his => 1 }.each do |all, busy|
      all.each { |fields| assert_equal busy, read(events: [ ours(**fields) ]).busy(day, day + 1.day).size, fields.inspect }
    end
  end

  test "a mark in somebody's invitation frees nothing: it names a block a plan here has, or had before he moved it" do
    assert_equal 1, read(events: [ ours ]).busy(day, day + 1.day).size, "no such plan"

    plan = plan_with(day + 14.hours)
    assert_equal 1, read(events: [ ours ]).busy(day, day + 1.day).size, "no such block"

    acting_as(:owner) { plan.track_event(:rearranged, particulars: { before: { blocks: [ block(day + 10.hours) ], left_out: [] } }) }
    assert_empty read(events: [ ours ]).busy(day, day + 1.day)
  end

  private
    # The plan the marks of this test name, with a block from this moment on.
    def plan_with(from) = Focus::Plan.create!(code: "FOCUS-0777", status: "substituido", starts_on: day, ends_on: day + 6.days, zone: "America/Sao_Paulo", blocks: [ block(from) ])
    def block(from) = Focus::Block.new(number: 1, task: "TASK-0901", starts_at: from, ends_at: from + 1.hour).dump

    def ours(**fields)
      event("Foco: Trocar a lâmpada", 10, description: "TASK-0901\n#{Brain::Extensions::Calendar.mark("FOCUS-0777", title: "Foco: Trocar a lâmpada", from: day + 10.hours, to: day + 11.hours)}", **fields)
    end

    def zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    def day = zone.local(2026, 12, 14)
    def now = day + 8.hours
    def reading(text, at: now) = Reading.new(code: "SRC-0100", key: "gcal-semana", text:, read_at: at)
    def read(**list) = Focus::Agenda.new(now:, readings: [ reading(list.to_json) ])
    def event(summary, hour, **fields) = { summary:, start: { dateTime: "2026-12-14T#{hour.to_s.rjust(2, "0")}:00:00-03:00" }, end: { dateTime: "2026-12-14T#{hour + 1}:00:00-03:00" }, **fields }
end

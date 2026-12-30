require "test_helper"

# The live job that takes what he approved to his calendar (P6-02c, spec/06 §3): one yes writes once, however often the run stops,
# and what he changed there stays his. The fake agent only (FakeCalendar).
class Doors::Calendar::SendingTest < ActiveSupport::TestCase
  include FakeCalendar, DiskFixtures

  setup do
    travel_to Current.zone.parse("2026-12-14 12:00")
    open_the_calendar
    @bread, @rye, @cake = event("Massa", "2026-12-15 08:00", "2026-12-15 08:30"), event("Centeio", "2026-12-15 09:00", "2026-12-15 10:00"), event("Bolo", "2026-12-16 08:00", "2026-12-16 09:00")
  end

  test "writes what he approved, with the tools of that alone, and spends his yes" do
    run = send_out(create: [ @bread, @rye ])

    assert_equal [ "concluido", "O seu agente diz que a agenda está como você aprovou." ], [ run.status, run.steps.sole.message ]
    assert_equal [ @bread, @rye ], events.values
    assert_equal [ %w[ list_events get_event ], %w[ list_events get_event create_event ] ], turns.pluck(:allowed)
    assert_equal turns.last[:asked], payload(create: [ @bread, @rye ]).except("agent"), "which agent it is, he read; it is not told so"
    assert_no_match(/skip-permissions|bypass/, @harness_machine.calls.last.argv.join(" "))
    assert_equal Approval.digest(payload(create: [ @bread, @rye ])), EgressEntry.door_runs.pluck(:payload_digest).uniq.sole
    assert_not Approval.active.exists?(approvable_type: "DoorSetting")
  end

  test "looks before it takes anything out, and leaves alone what lost its mark, moved or changed its text" do
    rolls = event("Pãezinhos", "2026-12-16 10:00", "2026-12-16 10:30")
    same, bare, moved, retitled = written(@bread, @rye, @cake, rolls)
    { bare => { "description" => "minhas notas" }, moved => { "start" => "2026-12-16T10:00:00-03:00", "end" => "2026-12-16T11:00:00-03:00" }, retitled => { "title" => "Pãezinhos, com a sócia" } }.each { |id, his| events[id].merge!(his) }
    before = events.except(same)
    run = send_out(delete: [ @bread.merge("id" => same), @rye.merge("id" => bare), @cake.merge("id" => moved), rolls.merge("id" => retitled) ])

    assert_equal before, events
    assert_equal [ %w[ list_events get_event ], %w[ list_events get_event delete_event ] ], turns.pluck(:allowed)
    assert_equal [ same ], turns.last[:asked]["delete"].pluck("id"), "the turn that deletes never hears of the others"
    assert_equal [ "concluido", "3 eventos ficaram de fora, porque alguém os mudou na agenda: o Brain não mexeu neles." ], [ run.status, run.steps.sole.message ]
  end

  test "a run the machine cut halfway is taken up again under the same yes, and asks for nothing twice" do
    self.dies = 2
    assert_raises(Interrupt) { send_out(create: [ @bread, @rye, @cake ]) }
    run = Run.last
    assert_equal [ 2, "rodando" ], [ events.size, run.status ]

    self.dies = nil
    acting_as(:owner) { run.resume } if run.reload.interrupted?
    run.execute_now

    assert_equal [ "concluido", "aviso", [ @bread, @rye ] ], [ run.reload.status, run.steps.sole.state, events.values ]
    assert_equal I18n.t("doors.calendar.sending.unsure", count: 1), run.steps.sole.message
    assert_equal [ %w[ list_events get_event ], 1 ], [ turns.last[:allowed], Approval.where(approvable_type: "DoorSetting").count ]

    assert_equal I18n.t("doors.calendar.sending.unsure_unshown"), refused { start(create: [ @bread, @cake ]) }
    run = send_out(create: [ @bread, @rye, @cake.merge("unsure" => true) ])
    assert_equal [ [ @bread, @rye, @cake ], "O seu agente diz que a agenda está como você aprovou." ], [ events.values, run.steps.sole.message ]
    assert_empty Doors::Calendar::Sending.unsure("focus")
  end

  test "what a cut run wrote and he changed before anybody read it is not written beside his" do
    { "its mark" => { "description" => "minhas notas" }, "its day" => { "start" => "2027-02-14T19:00:00-03:00", "end" => "2027-02-14T20:30:00-03:00" } }.each do |what, his|
      events.clear
      self.dies = 2
      assert_raises(Interrupt) { send_out(create: [ @bread, @rye, @cake ].map { it.merge(unsure_now(it)) }) }
      self.dies = nil
      events.values.first.merge!(his)
      run = take_up(Run.last)

      assert_equal [ 2, "aviso" ], [ events.size, run.steps.sole.state ], what
      assert_equal I18n.t("doors.calendar.sending.unsure", count: 2), run.steps.sole.message, what
    end
  end

  test "an event an earlier turn of the same yes read is found by its id, whatever he took from it" do
    new = many(40, 8)
    @harness_machine.answer = ->(call) { self.dies = (0 if turns.size == 2); answer_for(call) }
    assert_raises(Interrupt) { send_out(create: new) }
    @harness_machine.answer = ->(call) { self.dies = nil; answer_for(call) }
    id = events.keys.first
    events[id].merge!("description" => "minhas notas", "start" => "2027-02-14T19:00:00-03:00", "end" => "2027-02-14T20:30:00-03:00")
    run = take_up(Run.last)

    assert_includes turns[3][:asked]["ids"], id
    assert_equal 1, events.values.count { it["title"] == new.first["title"] }
    assert_match "Um evento ficou de fora, porque alguém o mudou", run.steps.sole.message
  end

  test "an agent that stops saying nothing is followed by a look, which tells what got written" do
    stops_after 1
    run = send_out(create: [ @bread, @rye, @cake ])

    assert_equal [ "falhou", "O agente parou no meio, e o Brain conferiu a agenda. Gravados: 1 de 3. Tirados: 0 de 0. Para o que falta, aprove outro envio." ], [ run.status, run.steps.sole.message ]
    acting_as(:owner) { run.retry }
    run.execute_now
    assert_equal [ "aviso", [ @bread ] ], [ run.reload.steps.sole.state, events.values ], "the two others may be there under another name"
  end

  test "what an earlier yes read says nothing of what a later one asked for, however close they came" do
    written(@bread)
    events.clear
    self.dies = 0
    assert_raises(Interrupt) { send_out(create: [ @bread ]) }
    self.dies = nil
    assert_equal({ "unsure" => true }, unsure_now(@bread))
    send_out(create: [ @bread.merge(unsure_now(@bread)) ])
    assert_empty unsure_now(@bread)
  end

  test "an event he changed after Brain wrote it is not written again" do
    self.dies = 1
    assert_raises(Interrupt) { send_out(create: [ @bread, @rye ]) }
    self.dies = nil
    events[events.keys.first]["title"] = "Massa, com a sócia"
    run = take_up(Run.last)

    assert_equal [ "Massa, com a sócia" ], events.values.pluck("title")
    assert_equal "Um evento ficou de fora, porque alguém o mudou na agenda: o Brain não mexeu nele. #{I18n.t("doors.calendar.sending.unsure", count: 1)}", run.steps.sole.message
  end

  test "an agent that did it all and could not say it is no failure" do
    @harness_machine.answer = ->(call) { self.mute = turns.one?; answer_for(call) }
    assert_equal [ "concluido", [ @bread ] ], [ send_out(create: [ @bread ]).status, events.values ]
  end

  test "writes nothing when the look says nothing, and says that nobody knows when the one after a write does not either" do
    self.mute = true
    run = send_out(create: [ @bread ])
    assert_equal [ "falhou", "O agente não disse como a sua agenda está. Nada foi gravado.", {} ], [ run.status, run.steps.sole.message, events ]

    @harness_machine.answer = ->(call) { self.mute = turns.size != 1; answer_for(call) }
    run = send_out(create: [ @bread ])
    assert_equal [ "falhou", "A resposta do agente não diz como a agenda ficou: nada confirma o que ele gravou." ], [ run.status, run.steps.sole.message ]
    assert_equal %w[ calendar_look calendar_events calendar_look ], Doors::Attempt.order(:id).last(3).pluck(:kind)
  end

  test "writes nothing when it cannot tell what is there" do
    id, = written(@bread)
    self.bends = ->(document) { document.merge(events: []) }
    run = send_out(create: [ @rye ], delete: [ @bread.merge("id" => id) ])

    assert_equal [ "falhou", [ @bread ], 1 ], [ run.status, events.values, turns.size ]
    assert_match "não disse tudo de um dos eventos", run.steps.sole.message
  end

  test "neither writes nor takes out an event whose time has come" do
    id, = written(@bread)
    travel_to Current.zone.parse("2026-12-15 07:50")
    rye = event("Centeio", "2026-12-15 08:30", "2026-12-15 09:30")
    run = send_out(create: [ rye ], delete: [ @bread.merge("id" => id) ]) { travel_to Current.zone.parse("2026-12-15 08:40") }
    assert_equal [ "concluido", [ @bread ], "2 eventos já tinham começado: ficaram como estavam." ], [ run.status, events.values, run.steps.sole.message ]
  end

  test "asks nobody's yes while it cannot leave, and never beside another send, a restore or an update" do
    job = Struct.new(:running?, :read)
    { Backup::Restore => [ job.new(false, { "status" => "succeeded" }), "restauração" ], Update => [ job.new(true), "atualização" ] }.each do |owner, (at_it, words)|
      standing_in(owner, :job, at_it) { assert_match words, refused { start(create: [ @bread ]) } }
    end
    start(create: [ @bread ])
    assert_match "Um envio à agenda está em andamento", refused { start(create: [ @rye ]) }
    Run.last.execute_now

    acting_as(:owner) { calendar_door.turn_off }
    assert_match "Foco na agenda está fechada: ligue-a em Portas", refused { start(create: [ @rye ]) }
    acting_as(:owner) { calendar_door.turn_on }
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    assert_match "Nenhum agente conectado", refused { start(create: [ @rye ]) }
    assert_equal 2, turns.size
  end

  test "a run that comes out of the queue beside a restore or another send writes nothing, and waits for him to try again" do
    run = start(create: [ @bread ])
    held = Original::MoveLock.take_to_move(Doors::Calendar::Sending::LOCK)
    run.execute_now
    assert_equal [ "falhou", I18n.t("doors.calendar.sending.left_working") ], [ run.reload.status, run.steps.sole.message ]
    assert_equal I18n.t("doors.calendar.sending.left_working"), refused { start(create: [ @rye ]) }
    held.release

    acting_as(:owner) { run.retry }
    just_before(Backup::Restore, :unsettled?) { raise Original::MoveLock::Restoring }
    run.execute_now
    assert_equal [ "falhou", I18n.t("doors.calendar.sending.restoring") ], [ run.reload.status, run.steps.sole.message ]
    assert_empty turns
  end

  test "a send that stopped is not taken up again once he gave a later yes" do
    self.mute = true
    stopped = send_out(create: [ @bread ])
    self.mute = false
    events.clear
    send_out(create: [ @rye ])

    acting_as(:owner) { stopped.retry }
    stopped.execute_now
    assert_equal [ "falhou", I18n.t("doors.calendar.sending.later"), [ @rye ] ], [ stopped.reload.status, stopped.steps.sole.message, events.values ]
  end

  test "takes out nothing he touched, whatever he touched, when the agent alone could tell" do
    touched = { "location" => "Sala 2", "attendees" => [ { "email" => "marina-demo@example.com" } ], "recurrence" => [ "RRULE:FREQ=WEEKLY" ], "meeting" => "https://meet.example.com/forno", "color" => "5",
      "reminders" => { "useDefault" => false }, "attachments" => [ { "title" => "Receita" } ], "availability" => "AVAILABILITY_FREE", "visibility" => "default" }

    [ :before, :between ].each do |moment|
      touched.each do |field, his|
        events.clear
        @harness_machine.answer = ->(call) { answer_for(call) }
        id, = written(@bread)
        change = -> { events[id][field] = his }
        change.() if moment == :before
        @harness_machine.answer = ->(call) { answer_for(call).tap { change.() if moment == :between } }
        run = send_out(delete: [ @bread.merge("id" => id) ])

        assert_equal [ { id => @bread.merge(field => his) }, "Um evento ficou de fora, porque alguém o mudou na agenda: o Brain não mexeu nele." ], [ events, run.steps.sole.message ], "#{field} #{moment}"
      end
    end
  end

  test "one he made last the whole day is his, and the others go on" do
    his, other = written(@bread, @rye)
    events[his].merge!("start" => "2026-12-15", "end" => "2026-12-16")
    run = send_out(create: [ @cake ], delete: [ @bread.merge("id" => his), @rye.merge("id" => other) ])

    assert_equal [ "concluido", "Um evento ficou de fora, porque alguém o mudou na agenda: o Brain não mexeu nele." ], [ run.status, run.steps.sole.message ]
    assert_equal [ "2026-12-15", @cake["start"] ], events.values.pluck("start")
  end

  test "writes no second copy of what is there already, even on a first send" do
    put(@bread)
    run = send_out(create: [ @bread, @rye ])
    assert_equal [ [ @bread, @rye ], [ @rye ], "O seu agente diz que a agenda está como você aprovou." ], [ events.values, turns.last[:asked]["create"], run.steps.sole.message ]
  end

  test "what he approved to stay is written again only when it is gone, and never beside one he took the mark from" do
    stays, bare = written(@bread, @rye)
    events[bare]["description"] = "minhas notas"
    send_out(create: [ @bread.merge("id" => stays), @rye.merge("id" => bare), @cake.merge("id" => "apagado1") ])

    assert_equal [ [ stays, bare, "apagado1" ], [ @cake ] ], [ turns.first[:asked]["ids"], turns.last[:asked]["create"] ]
    assert_equal [ @bread, @rye.merge("description" => "minhas notas"), @cake ], events.values
  end

  test "a second copy comes out only while the first is there as Brain wrote it" do
    first, copy = 2.times.map { events.clear && written(@bread).sole }
    both = -> { events.replace(first => @bread.dup, copy => @bread.dup) && turns.clear }
    asked = { create: [ @bread.merge("id" => first) ], delete: [ @bread.merge("id" => copy) ] }

    both.()
    send_out(**asked)
    assert_equal [ first ], events.keys

    { "gone" => -> { events.delete(first) }, "his" => -> { events[first]["location"] = "Sala 2" } }.each do |what, change|
      both.()
      change.()
      before = events.deep_dup
      run = send_out(**asked)
      assert_equal [ before, 1, "O seu agente diz que a agenda está como você aprovou." ], [ events, turns.size, run.steps.sole.message ], "#{what}: the copy is the block now"
    end
  end

  test "takes out only what it recorded as it wrote it, never what a look brought" do
    found = put(@bread)
    send_out(create: [ @bread, @rye ])
    asked = { delete: [ @bread.merge("id" => found) ] }
    assert_equal I18n.t("doors.calendar.sending.unrecorded"), refused { start(**asked) }

    acting_as(:owner) do
      approval = Current.set(via: "ui") { Approval.grant(calendar_door, payload: payload(**asked)) }
      run = Run.start("calendar_send", arguments: { door: "focus", approval: approval.id, command: "focus.show", params: {}, payload: payload(**asked) })
      run.execute_now
      assert_equal [ "falhou", I18n.t("doors.calendar.sending.unrecorded"), true ], [ run.reload.status, run.steps.sole.message, events.key?(found) ]
    end
  end

  test "an agent that says an event that was there is the one it wrote fails, and that event is never Brain's" do
    put(@rye, id: "dosocio")
    send_out(create: [ @rye ])
    self.bends = ->(document) { turns.last[:allowed].include?("create_event") ? document.merge(events: document[:events].map { it.merge("id" => "dosocio") }) : document }
    run = send_out(create: [ @bread ])

    assert_equal [ "falhou", I18n.t("doors.calendar.failures.again", count: 1, ids: "dosocio") ], [ run.status, run.steps.sole.message ]
    assert_empty Doors::Attempt.written_there("focus", [ "dosocio" ])
  end

  test "says when the agent counts more events of Brain's than there should be" do
    2.times { put(@bread) }
    self.bends = ->(document) { turns.last[:asked].key?("ids") ? document.merge(events: [], marked: 0) : document }
    run = send_out(create: [ @bread ])

    assert_equal [ "aviso", "O seu agente contou na agenda 3 eventos com a marca do Brain, e o Brain esperava 1. Pode haver um repetido ou faltando, ou a agenda mudou durante o envio: confira." ], [ run.steps.sole.state, run.steps.sole.message ]

    self.bends = ->(document) { turns.last[:asked].key?("ids") ? document.merge(events: []) : document }
    assert_equal [ "falhou", 3 ], [ send_out(create: [ @rye ]).status, events.size ], "a look that counts more than it lists says nothing"
  end

  test "a send that ended spends the yes, though what was left had begun, or was all there" do
    put(@bread)
    send_out(create: [ @bread ])
    assert_not Approval.active.exists?(approvable_type: "DoorSetting")

    @harness_machine.answer = ->(call) { answer_for(call).tap { travel_to Current.zone.parse("2026-12-21 08:00") if turns.size == 3 } }
    run = send_out(create: many(40, 13))
    assert_match "já tinham começado", run.steps.sole.message
    assert_not Approval.active.exists?(approvable_type: "DoorSetting")
  end

  test "a yes he takes back between two turns stops the send, which says that a part may have gone" do
    @harness_machine.answer = ->(call) { answer_for(call).tap { acting_as(:owner) { Approval.last.withdraw } if turns.size == 2 } }
    run = send_out(create: many(40, 8))
    assert_equal [ "falhou", I18n.t("doors.calendar.sending.cut_short"), turns.last[:asked]["create"].size ], [ run.status, run.steps.sole.message, events.size ]
  end

  test "the agent holds the lock of the send while it works" do
    held = []
    @harness_machine.answer = ->(call) { held << [ call.lock.closed?, Original::MoveLock.held?(Doors::Calendar::Sending::LOCK), File.basename(call.lock.path) ]; answer_for(call) }
    send_out(create: [ @bread ])
    assert_equal [ [ false, true, Doors::Calendar::Sending::LOCK ] ] * 2, held
    assert_not Original::MoveLock.held?(Doors::Calendar::Sending::LOCK)
  end

  test "fails and names the event the agent says it took out and was not given" do
    id, = written(@bread)
    put(@rye.merge("description" => "Pauta"), id: "dosocio")
    self.bends = ->(document) { turns.last[:allowed].include?("delete_event") ? document.merge(gone: document[:gone] + [ "dosocio" ]) : document }
    run = send_out(delete: [ @bread.merge("id" => id) ])

    assert_equal [ "falhou", "O agente disse que mexeu num evento que você não aprovou (dosocio). Confira a sua agenda." ], [ run.status, run.steps.sole.message ]
  end

  test "a send too long for one turn goes in several under the one yes, each a part of what he read" do
    old, new = many(30, 8), many(30, 13, code: "FOCUS-0902")
    ids = written(*old)
    asked = payload(create: new, delete: old.zip(ids).map { |event, id| event.merge("id" => id) })
    run = send_out(**asked.slice("create", "delete").symbolize_keys)

    assert_equal [ "concluido", "O seu agente diz que a agenda está como você aprovou.", new ], [ run.status, run.steps.sole.message, events.values ]
    parts = turns.drop(1).pluck(:asked)
    register = EgressEntry.door_runs.last(turns.size)
    assert_operator parts.size, :>, 2
    %w[ create delete ].each { |list| assert_equal asked[list], parts.flat_map { it[list] } }
    assert(@harness_machine.calls.all? { it.argv[2].length <= Harness::Restriction::PROMPT_MAX })
    assert_equal [ Approval.digest(asked) ], register.pluck(:payload_digest).uniq
    assert_not Approval.active.exists?(approvable_type: "DoorSetting")
  end

  test "a send that stops between two turns goes on from there, and one whose approval no longer stands writes no more" do
    new = many(40, 8)
    @harness_machine.answer = ->(call) { self.dies = (2 if turns.size == 2); answer_for(call) }
    assert_raises(Interrupt) { send_out(create: new) }
    assert_operator events.size, :<, 40
    first, second = events.size, turns.last[:asked]["create"]
    @harness_machine.answer = ->(call) { self.dies = nil; answer_for(call) }
    run = take_up(Run.last)
    assert_operator first, :>, 2
    assert_equal [ "aviso", new - second.drop(2) ], [ run.steps.sole.state, events.values ], "what the cut turn was asked for is not asked for again"
    assert_equal I18n.t("doors.calendar.sending.unsure", count: second.size - 2), run.steps.sole.message

    events.clear
    turns.clear
    new = many(40, 13, code: "FOCUS-0902")
    @harness_machine.answer = ->(call) { answer_for(call).tap { just_before(ExtensionCommand, :served) { raise Brain::Error::Validation, "o plano mudou" } if turns.size == 2 } }
    run = send_out(create: new)
    assert_equal [ "falhou", I18n.t("doors.calendar.sending.cut_short"), turns.last[:asked]["create"].size ], [ run.status, run.steps.sole.message, events.size ]
    assert_operator events.size, :<, 40
  end

  test "says that an event is too long for the agent, before his yes" do
    assert_equal I18n.t("doors.calendar.sending.too_long"), refused { start(create: [ @bread, event("Pão #{"a" * 9000}", "2026-12-15 08:00", "2026-12-15 08:30") ]) }
  end

  test "an agent alone, nobody present and a relay without his literal yes start nothing" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_raises(refusal) { acting_as(who) { start_as_it_is(create: [ @bread ]) } }
    end
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Current.set(via: "mcp", quote: "pode ser") { start_as_it_is(create: [ @bread ]) } } }
    assert_equal [ 0, [] ], [ Run.where(kind: "calendar_send").count, turns ]

    run = acting_as(:agent) { Current.set(via: "mcp", quote: "Aprovo") { start_as_it_is(create: [ @bread ]) } }
    run.execute_now
    assert_equal [ "concluido", "Aprovo" ], [ run.reload.status, Approval.last.quote ]
  end

  test "a payload that is not the approved one never leaves, and a part adds nothing to it" do
    run = start(create: [ @bread ])
    run.update!(arguments: run.arguments.merge("payload" => payload(create: [ @rye ])))
    run.execute_now
    assert_equal [ "falhou", [] ], [ run.reload.status, turns ]

    acting_as(:owner) do
      Approval.grant(calendar_door, via: "ui", payload: payload(create: [ @bread ]))
      assert_raises(ArgumentError) { Doors::AgentRun.call("focus", payload: payload(create: [ @bread ]), rest: payload(create: [ @bread, @rye ])) }
      assert_raises(ArgumentError) { Doors::AgentRun.call("focus", payload: payload(create: [ @bread ]), rest: payload(create: [ @bread ]).merge("visibility" => "public")) }
    end
    assert_empty turns
  end

  test "a look alone does not spend his yes" do
    acting_as(:owner) do
      approval = Approval.grant(calendar_door, via: "ui", payload: payload(create: [ @bread ]))
      assert_predicate Doors::AgentRun.call("focus", payload: payload(create: [ @bread ]), approval:, look: true), :ok?
      assert Approval.active.exists?(approval.id)
    end
  end

  private
    def payload(create: [], delete: [])
      Brain::Extensions::Calendar.payload(create:, delete:, from: Current.zone.parse("2026-12-14"), to: Current.zone.parse("2026-12-21"))
    end

    # So many events with long titles, ten a day, one each half hour from this hour on.
    def many(count, hour, code: "FOCUS-0901")
      (0...count).map do |index|
        from = Current.zone.parse("2026-12-15 #{hour}:00") + (index / 10).days + (index % 10) * 30.minutes
        event("Revisar o contrato da reforma com o empreiteiro e a contadora, item #{index}", from.to_s, (from + 30.minutes).to_s, code:)
      end
    end

    def start(**asked) = acting_as(:owner) { Current.set(via: "ui") { start_as_it_is(**asked) } }
    def start_as_it_is(**asked) = Doors::Calendar::Sending.start(calendar_door, payload: payload(**asked), command: "focus.show", params: {})

    # Puts them there by a send of Brain's, and answers their ids.
    def written(*list)
      before = events.keys
      send_out(create: list)
      turns.clear
      (events.keys - before).tap { assert_equal list.size, it.size }
    end

    def unsure_now(event) = Doors::Calendar.mark_of(event).in?(Doors::Calendar::Sending.unsure("focus")) ? { "unsure" => true } : {}

    def take_up(run)
      acting_as(:owner) { run.resume } if run.reload.interrupted?
      run.execute_now
      run.reload
    end

    def send_out(**asked)
      start(**asked).tap { yield if block_given? }.tap(&:execute_now).reload
    end

    def standing_in(owner, method, answer)
      original = owner.method(method)
      owner.define_singleton_method(method) { answer }
      yield
    ensure
      owner.define_singleton_method(method, original)
    end

    def refused(&)
      error = nil
      assert_no_difference(-> { Approval.count }) { error = assert_raises(Brain::Error::Validation, &) }
      error.message
    end
end

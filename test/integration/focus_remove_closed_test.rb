require "test_helper"

# Auto-sync's one write in his calendar (P-11, P-12, P-13; P6-02f): a round takes out the blocks still ahead of tasks that closed, with nobody present, and
# each has its undo. The agent and the calendar are fake.
class FocusRemoveClosedTest < ActionDispatch::IntegrationTest
  include MachineZone, FakeCalendar, DiskFixtures, ConnectorsAlone

  LOOKS, DELETES = %w[ get_event list_events ], %w[ delete_event get_event ]
  # All that he can change in an event.
  CHANGES = { "title" => "Foco: outro", "start" => "2026-12-17T08:00:00-03:00", "end" => "2026-12-15T23:00:00-03:00", "description" => "TASK sem marca", "attendees" => [ "marina-demo" ], "location" => "Padaria",
    "visibility" => "public", "availability" => "free", "recurrence" => [ "RRULE:FREQ=DAILY" ], "meeting" => "https://meet.example.com/demo", "color" => "5", "attachments" => [ "ficha" ],
    "reminders" => { "useDefault" => false, "overrides" => [ 5 ] } }.freeze

  setup do
    @trouble = Doors::Apart.method(:trouble).unbind
    travel_to Current.zone.parse("2026-12-14 12:00")
    open_the_calendar
    Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
    @plan = acting_as(:owner) { Focus::Plan.make }
    send_the_plan
    @blocks = @plan.blocks
    # One task has one block in it, and the other two.
    @one = @blocks.find { |block| blocks_of(block).one? }
    @two = @blocks.find { |block| blocks_of(block).many? }
    turns.clear
    get dev_session_path
  end

  teardown { Doors::Apart.singleton_class.remove_method(:trouble); Doors::Apart.singleton_class.define_method(:trouble, @trouble) }

  test "takes out the blocks still ahead of a closed task, each listed with its undo, and nothing else" do
    his = put(event("Reunião", "2026-12-15 08:15", "2026-12-15 08:45").merge("description" => "Pauta"), id: "dosocio")
    close @one

    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
    assert_equal [ LOOKS, DELETES, LOOKS ], turns.map { it[:allowed].sort }, "each turn has the tools it needs and no other"
    assert_equal %w[ calendar delete timeZone ], turns.second[:asked].keys.sort
    assert_equal [ his, *ids_of(@blocks - blocks_of(@one)) ].sort, events.keys.sort

    removed = Event.where(action: "focus_removed").sole
    assert_equal [ @plan, "sistema", "unattended", "extension", "focus" ], [ removed.eventable, removed.prov, removed.presence, removed.actor_kind, removed.actor_name ]
    assert_equal @one.task, removed.particulars["task"]
    assert_equal :undoable, removed.undo_state
    get "/"
    assert_select "[data-done-alone='1']", /fez 1 coisa sozinho hoje/
    get activity_done_alone_path
    assert_select "tr[data-done-alone='#{removed.id}'] [data-command=undo-entry]"
    get activity_path
    assert_select "[data-activity-what]", text: /Tirou da agenda o bloco de foco de #{@one.task}, tarefa fechada, em 15\/12/

    assert_equal [ [ "unattended", nil ] ], EgressEntry.door_runs.last(3).map { [ it.presence, it.approval_id ] }.uniq
    assert_equal [ [ "unattended", nil, "sistema" ] ], Doors::Attempt.last(3).map { [ it.presence, it.approval_id, it.events.sole.prov ] }.uniq
    get settings_privacy_path
    assert_response :success

    turns.clear
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
  end

  test "the ways a task closes: done, dropped, or merged into another; one that is only moved keeps its blocks" do
    task = Task.find_by!(code: @two.task)
    task.update_columns(status: "aguardando")
    assert_empty listed

    task.update_columns(status: "aberta")
    { "closed" => -> { task.close }, "dropped" => -> { task.drop(reason: "não vai mais") }, "merged" => -> { task.merge(into: @one.task) } }.each do |how, act|
      ApplicationRecord.transaction do
        acting_as(:owner, &act)
        assert_equal ids_of(blocks_of(@two)).sort, listed.pluck("id").sort, how
        raise ActiveRecord::Rollback
      end
      task.reload
    end
  end

  test "a block he changed stays, and so does one Brain has no record of writing" do
    close @one
    id = ids_of(blocks_of(@one)).first
    events[id]["location"] = "Padaria"
    copy = put(events[id].except("location"))

    assert_equal "Nenhum bloco tirado da agenda. 1 ficou, porque alguém o mudou na agenda.", round
    assert_equal [ LOOKS ], turns.map { it[:allowed].sort }
    assert_operator events, :key?, id
    assert_operator events, :key?, copy
    assert_empty Event.where(action: "focus_removed")

    turns.clear
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
  end

  test "never a block that has begun or passed, nor one that would begin while the agent works" do
    close @one
    travel_to @one.starts_at - 30.minutes
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
    travel_to @one.starts_at + 1.minute
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
    travel_to @one.starts_at - 31.minutes
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
  end

  test "judges the hour again right before it deletes" do
    close @one
    after_the_look { travel_to @one.starts_at - 10.minutes }
    assert_equal "Nenhum bloco tirado da agenda. 1 ficou: a tarefa foi reaberta, o bloco está para começar ou algo mudou no caminho.", round
    assert_equal 3, events.size
  end

  test "a task reopened between the look and the delete keeps its block, and one reopened later brings nothing back" do
    close @one
    after_the_look { Task.find_by!(code: @one.task).update_columns(status: "aberta") }
    assert_match "Nenhum bloco tirado da agenda.", round
    assert_equal [ LOOKS ], turns.map { it[:allowed].sort }
    assert_equal 3, events.size

    close @one
    round
    left = events.keys
    Task.find_by!(code: @one.task).update_columns(status: "aberta")
    turns.clear
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
    assert_equal left, events.keys
  end

  test "asks nothing of any agent with the door shut, the extension off, the action turned off, or no agent" do
    close @one
    acting_as(:owner) { calendar_door.turn_off }
    assert_skipped(/Foco na agenda está fechada/)
    acting_as(:owner) { calendar_door.turn_on }

    acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: false) }
    assert_skipped "Tirar da agenda os blocos de tarefas fechadas está desligado, no Foco."
    acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: true) }

    acting_as(:owner) { Extension.find_by!(name: "focus").turn_off }
    assert_skipped "extensão Foco desligada: nada a tirar da agenda"
    acting_as(:owner) { Extension.turn_on("focus") }

    Harness.update_all(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    assert_skipped(/Nenhum agente conectado/)
    assert_equal 3, events.size
  end

  test "the action turned off, or another job begun, between the look and the delete stops it there" do
    close @one
    after_the_look { acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: false) } }
    assert_match "Nenhum bloco tirado da agenda.", round

    acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: true) }
    after_the_look { trouble_is(:importing) }
    assert_match "Nenhum bloco tirado da agenda.", round

    trouble_is nil
    after_the_look { Run.create!(kind: "calendar_send", status: "na-fila", presence: "owner", actor_kind: "owner") }
    assert_match "Nenhum bloco tirado da agenda.", round
    assert_equal 3, events.size
  end

  test "works beside no send, waiting or at work, nor a restore, an import or an update" do
    close @one
    ask_for "apply"
    waiting = Run.where(kind: "calendar_send").last
    assert waiting.queued?
    assert_skipped(/Um envio à agenda está em andamento/)
    waiting.update!(status: "cancelado")

    %i[ restoring importing updating ].each do |trouble|
      trouble_is trouble
      assert_skipped(/#{I18n.t(trouble, scope: "doors.calendar.sending").first(20)}/)
    end
    trouble_is nil

    Original::MoveLock.take(Doors::Calendar::Sending::LOCK).then do |lock|
      assert_skipped(/o agente do envio anterior ainda está com a sua agenda/)
    ensure
      lock.release
    end
    assert_equal 3, events.size
  end

  test "a round that was cut says what it does not know, and the next one asks only for what is there still" do
    @blocks.each { close it }
    self.dies = 1
    assert_raises(Interrupt) { round }
    self.dies = nil
    assert_equal 2, events.size
    assert_equal %w[ unknown ], Doors::Calendar::Removal.asked_out("focus").map(&:state).uniq
    get "/foco"
    assert_select "[data-focus-sync-unknown]", text: /pediu para tirar 3 blocos e não sabe se eles saíram/
    assert_select "[data-focus-sync-unknown] li", 3
    assert_empty Event.where(action: "focus_removed")

    turns.clear
    assert_equal "2 blocos de tarefas fechadas tirados da agenda.", round
    assert_equal 2, turns.second[:asked]["delete"].size, "what left already is not asked for again"
    assert_empty events
    assert_equal [ true, nil, nil ], Event.where(action: "focus_removed").order(:id).map { it.particulars["found"] }
    get activity_path
    assert_select "[data-activity-what]", text: /não o viu sair na hora, e depois viu que ele não está mais lá/, count: 1
    get "/foco"
    assert_select "[data-focus-sync-unknown]", 0
  end

  test "what a send of his read of a cut round is recorded, though there is nothing left to take out" do
    close @one
    after_the_look { self.mute = true }
    assert_raises(Run::Failure) { round }
    self.mute = nil
    assert_equal %w[ unknown ], Doors::Calendar::Removal.asked_out("focus").map(&:state)
    ask_for "apply"
    Run.where(kind: "calendar_send").last.execute_now
    assert_empty Event.where(action: "focus_removed")

    turns.clear
    acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: false) }
    assert_skipped "Tirar da agenda os blocos de tarefas fechadas está desligado, no Foco."
    assert removed.particulars["found"]
  end

  test "only a run with nobody present goes without an approval" do
    close @one
    round
    [ Doors::Attempt.last, EgressEntry.door_runs.last ].each do |row|
      assert_predicate row.dup, :valid?
      %w[ owner agent system ].each { |presence| assert row.dup.tap { it.presence = presence }.invalid?, "#{row.class} #{presence}" }
    end
  end

  test "an agent that stops halfway is followed by a look, and what left has its undo" do
    @blocks.each { close it }
    stops_after 1
    error = assert_raises(Run::Failure) { round }
    assert_match "O agente parou no meio, e o Brain conferiu a agenda.", error.message
    assert_equal [ LOOKS, DELETES, LOOKS ], turns.map { it[:allowed].sort }
    assert_equal 1, Event.where(action: "focus_removed").count
    round
    assert_equal 3, Event.where(action: "focus_removed").count
  end

  test "an agent that did what nobody asked fails the step, and is told by the event's id" do
    close @one
    self.bends = ->(document) { document[:gone].to_a.any? ? document.merge(gone: document[:gone] + [ "outroevento" ]) : document }
    error = assert_raises(Run::Failure) { round }
    assert_match "outroevento", error.message
  end

  test "his Desfazer writes that very block again, which no later round takes out" do
    close @one
    block = events[ids_of(blocks_of(@one)).first]
    round
    get "/foco"
    assert_select "[data-focus-sync-removed] li[data-focus-out=out]", 1
    assert_select "[data-command=focus-apply]", text: "Conferir e repor"

    assert_no_difference -> { events.size } do
      post event_undo_path(removed), headers: { "Referer" => "http://127.0.0.1/foco" }
    end
    assert_redirected_to "http://127.0.0.1/foco"
    follow_redirect!
    assert_select "#toasts", text: /Você pediu para desfazer.*O seu agente está fazendo isso agora/m
    assert_select "[data-focus-out=returning]", text: /voltando para a agenda/

    run = Run.where(kind: "calendar_send").last
    assert_equal [ "owner", removed.id ], [ run.presence, Event.where(action: "focus_put_back").sole.undoes_event_id ]
    turns.clear
    run.execute_now
    assert_equal "concluido", run.reload.status, run.steps.sole.message
    assert_equal [ LOOKS, %w[ create_event get_event list_events ] ], turns.map { it[:allowed].sort }
    assert_includes events.values, block
    assert_equal :undone, removed.undo_state
    get "/foco"
    assert_select "[data-focus-out=back]", text: /voltou para a agenda/

    turns.clear
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
    assert_not Focus::Delivery.putting(@plan).waits?, "his plan does not ask to take it out either"
  end

  test "each removal of a plan has an undo of its own, and none stands in the way of the plan's" do
    close @two
    round
    first, last = Event.where(action: "focus_removed").order(:id).to_a
    assert_equal %i[ undoable undoable ], [ first, last ].map(&:undo_state)
    Current.set(presence: "owner", via: "ui") { first.undo }
    assert_equal %i[ undone undoable ], [ first, last ].map(&:undo_state)
    assert_equal :undoable, @plan.events.find_by!(action: "focus_planned").undo_state

    acting_as(:owner) { @plan.reload.take_out(@one.number, seal: @plan.digest) }
    Run.where(kind: "calendar_send").last.execute_now
    Current.set(presence: "owner", via: "ui") { last.undo }
    assert_equal :undoable, @plan.events.find_by!(action: "focus_rearranged").undo_state
  end

  test "the undo is his: an agent alone and a run with nobody present are refused, and a relay needs his literal words" do
    close @one
    round
    acting_as(:agent) { assert_raises(Brain::Error::GateRequired) { removed.undo(prov: "observado", source: "teste") } }
    acting_as(:unattended) { assert_raises(Brain::Error::ForbiddenPresence) { removed.undo(prov: "observado", source: "teste") } }
    Current.set(**PRESENCE_CASES[:relay], via: "mcp") { assert_raises(Brain::Error::GateRequired) { removed.undo(prov: "declarado", source: "chat") } }
    assert_empty Run.where(kind: "calendar_send").where(status: "na-fila")

    Current.set(**PRESENCE_CASES[:relay], via: "mcp", quote: "aprovo") { removed.undo(prov: "declarado", source: "chat") }
    assert_equal "aprovo", Run.where(kind: "calendar_send").last.quote
  end

  test "says why the undo cannot go now: the hour came, the door is shut, a send is at work" do
    close @one
    round
    at = Time.current
    { "A hora desse bloco já chegou" => -> { travel_to @one.starts_at }, "Foco na agenda está fechada" => -> { travel_to at; acting_as(:owner) { calendar_door.turn_off } } }.each do |why, change|
      change.call
      post event_undo_path(removed), headers: { "Referer" => "http://127.0.0.1/foco" }
      follow_redirect!
      assert_select "#toasts", text: /#{why}.*Nada foi desfeito/m
    end
    assert_empty Event.where(action: "focus_put_back")
    assert_equal :undoable, removed.undo_state
  end

  test "a block he brought back in the calendar itself, after a round took it out, stays" do
    close @one
    id = ids_of(blocks_of(@one)).first
    block = events[id]
    round
    events[id] = block
    ask_for "apply"
    Run.where(kind: "calendar_send").last.execute_now
    events[id] = block
    turns.clear
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
  end

  test "neither the plan nor its file puts the block of a closed task in the calendar" do
    close @one
    acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
    titles = Focus::Entry.ahead(@plan, Brain::Extensions.now).map { it.block.task }
    assert_not_includes titles, @one.task
    assert_no_match @one.task, Focus::CalendarFile.new(@plan, now: Brain::Extensions.now).to_s
    assert_not Focus::Delivery.putting(@plan).waits?, "Auto-sync takes it out: nothing waits for him in Revisão"
    acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: false) }
    assert Focus::Delivery.putting(@plan).waits?, "with that off, it is his to decide"

    acting_as(:owner) { Preference.current.change_auto_sync(enabled: false, remove_closed: true) }
    assert Focus::Delivery.putting(@plan).waits?, "and with no round to come too"
    assert_equal [ @plan.code ], Focus::Waiting.call.map(&:code)
  end

  test "a send refused while a round works says that it is the round" do
    close @one
    said = nil
    after_the_look { said = [ Doors::Calendar::Sending.busy, Brain::Extensions::Calendar.at_work? ] }
    round
    assert_equal [ "O Auto-sync está tirando da sua agenda os blocos de tarefas fechadas. Espere uns minutos e tente de novo.", true ], said
  end

  test "nobody else runs it, and a run with nobody present neither writes nor takes out what Brain has no record of" do
    close @one
    payload = listed_payload
    run = ->(who, action, asked) { acting_as(who) { Doors::AgentRun.unattended("focus", action:, payload: asked, look: true) } }

    %i[ owner relay agent system ].each { |who| assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { run.(who, :remove_closed, payload) } }
    assert_raises(Brain::Error::ForbiddenPresence) { run.(:unattended, :create, payload) }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Doors::AgentRun.call("focus", payload:) } }
    assert_raises(ArgumentError) { run.(:unattended, :remove_closed, payload.merge("create" => [ payload["delete"].first.except("id") ])) }
    assert_raises(ArgumentError) { run.(:unattended, :remove_closed, payload.merge("kind" => "drive_doc")) }
    assert_raises(Brain::Error) { run.(:unattended, :remove_closed, payload.merge("delete" => [ payload["delete"].first.merge("id" => "outroevento") ])) }
    assert_empty turns

    assert_raises(ArgumentError) { Doors::Calendar::Removal.new(nil, calendar_door, :remove_closed, listed: nil, told: nil) }
    assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Brain::Extensions::Calendar.put_back("focus", payload:) } }
    assert_raises(ArgumentError) { acting_as(:unattended) { Brain::Extensions::Calendar.take_out("focus", :remove_closed, listed: -> { }, told: -> { }) } }
  end

  test "his consent to the door is to what it does by itself too: a manifest that says otherwise asks him again" do
    assert_equal %w[ remove_closed ], calendar_door.declaration[:unattended]
    calendar_door.update_columns(declaration_fingerprint: Approval.digest(calendar_door.declaration.except(:unattended)))
    close @one

    assert calendar_door.consent_changed?
    assert_skipped(/mudou/)
    DoorSetting.where.not(door: "focus").select(&:declaration).each { |other| assert_not other.declaration.key?(:unattended), "#{other.door}'s consent stands as it was" }
  end

  test "he turns it off and on again on Foco's card, and nowhere else sends him back there" do
    get "/foco"
    assert_select "[data-focus-sync=on] [data-command=focus-remove-closed][aria-checked=true][aria-keyshortcuts=s]"
    patch settings_routine_auto_sync_path, params: { auto_sync: { remove_closed: "false" }, return_to: "/foco" }
    assert_redirected_to "/foco"
    follow_redirect!
    assert_select "#toasts", text: /O Auto-sync não mexe mais na sua agenda/
    assert_select "[data-focus-sync=off] [data-command=focus-remove-closed][aria-checked=false]"
    patch settings_routine_auto_sync_path, params: { auto_sync: { remove_closed: "true" }, return_to: "https://example.com/foco" }
    assert_redirected_to settings_routine_path
    assert AutoSync::Settings.current.remove_closed?
  end

  test "a block that left has its line and its undo whatever the agent says of it, once a look does not find it" do
    [ @one, @two ].zip([
      ->(answer, there) { answer.merge(events: there) },
      ->(answer, there) { answer.merge(status: "falhou", gone: [], events: there) } ]).each do |block, lie|
      close block
      there = ids_of(blocks_of(block)).map { read(it) }
      on_the_delete { |answer| lie.(answer, there) }
      assert_match(/\A(1 bloco|2 blocos) de/, round)
      assert_equal blocks_of(block).size, Event.where(action: "focus_removed").count { it.particulars["task"] == block.task && it.undo_state == :undoable }
    end
    assert_empty events
    get "/foco"
    assert_select "[data-focus-out=out]", 3
    assert_select "[data-focus-sync-unknown]", 0
  end

  test "what the agent says it took out and did not is a warning, has no line, and is asked for again" do
    close @one
    before = events.deep_dup
    on_the_delete { |answer| answer.tap { events.replace(before) } }
    assert_equal "Nenhum bloco tirado da agenda. O agente disse que tirou 1 bloco que ainda está na agenda: a próxima rodada pede de novo.", assert_raises(Run::Warning) { round }.message
    assert_empty Event.where(action: "focus_removed")

    @bends = nil
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
    assert_equal 1, Event.where(action: "focus_removed").count
  end

  test "another event of Brain's that went meanwhile, and that the agent does not mention, is a warning" do
    close @one
    on_the_delete { |answer| answer.tap { events.delete(ids_of(blocks_of(@two)).first) } }
    said = assert_raises(Run::Warning) { round }.message
    assert_match "1 bloco de tarefa fechada tirado da agenda. O agente contou na agenda 1 eventos com a marca do Brain, e o Brain esperava 2.", said
    assert_equal 1, Event.where(action: "focus_removed").count
  end

  test "an answer that no look confirms is not known, and the next round finds out" do
    @blocks.each { close it }
    calendar = @harness_machine.answer
    @harness_machine.answer = ->(call) { self.mute = turns.size >= 2; calendar.call(call) }
    one_at_a_time do
      assert_equal "O Brain pediu para tirar 2 blocos, não conseguiu conferir a agenda depois e não sabe quais saíram. A próxima rodada que puder olhar a agenda confere, antes de pedir de novo.", assert_raises(Run::Failure) { round }.message
    end
    assert_equal [ LOOKS, DELETES, DELETES, LOOKS ], turns.map { it[:allowed].sort }, "one that did not go well is the last"
    assert_empty Event.where(action: "focus_removed"), "the word of the agent that deletes is not enough"
    assert_equal %w[ unknown ], Doors::Calendar::Removal.asked_out("focus").map(&:state).uniq

    @harness_machine.answer = calendar
    self.mute = nil
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
    assert_equal [ nil, true, nil ], Event.where(action: "focus_removed").order(:id).map { it.particulars["found"] }
    assert_equal [ LOOKS, DELETES, LOOKS ], turns.drop(4).map { it[:allowed].sort }
    assert_equal 1, turns[5][:asked]["delete"].size, "nothing is asked for twice"
  end

  test "a turn that did not go well leaves the others to the next round, and the step says so" do
    @blocks.each { close it }
    one_at_a_time do
      on_the_delete { { nada: 1 } }
      assert_equal "O agente parou no meio, e o Brain conferiu a agenda. O que saiu está em Atividade; o que ficou é da próxima rodada.", assert_raises(Run::Failure) { round }.message
    end
    assert_equal [ 2, 1 ], [ events.size, Event.where(action: "focus_removed").count ]
  end

  CHANGES.each_slice(3) do |changes|
    { "before the look" => :before, "between the look and the delete" => :between }.each do |moment, at|
      test "a block he changed #{moment} stays, and the round says so: #{changes.map(&:first).join(", ")}" do
        @blocks.each { close it }
        ids = @blocks.first(changes.size).flat_map { |block| ids_of([ block ]) }
        change = -> { ids.zip(changes).each { |id, (field, value)| events[id] = events[id].merge(field => value) } }
        at == :before ? change.call : before_the_delete(&change)

        said = begin
          round
        rescue Run::Warning => warning
          warning.message
        end
        assert_match(changes.one? ? "1 ficou, porque alguém o mudou na agenda." : "#{changes.size} ficaram, porque alguém os mudou na agenda.", said)
        assert_equal ids.sort, events.keys.sort
        assert_equal @blocks.size - changes.size, Event.where(action: "focus_removed").count
      end
    end
  end

  test "a block that begins while the agent works stays" do
    close @one
    before_the_delete { travel_to @one.starts_at }
    assert_raises(Run::Failure) { round }
    assert_equal 3, events.size
    assert_empty Event.where(action: "focus_removed")
  end

  test "a block that crosses midnight is judged by its own hour, whatever day it is in UTC" do
    Shift.delete_all
    Shift.create!(weekday: 2, start_time: "23:15", end_time: "00:45")
    from, to = [ "2026-12-15 23:30", "2026-12-16 00:30" ].map { Current.zone.parse(it) }
    @plan = acting_as(:owner) { Focus::Plan.make }
    acting_as(:owner) do
      @plan.take_out(@plan.blocks.second.number, seal: @plan.digest) while @plan.blocks.many?
      @plan.move(@plan.blocks.sole.number, seal: @plan.digest, starts_at: from, ends_at: to)
    end
    block = @plan.reload.blocks.sole
    assert_equal [ 15, 16 ], [ block.starts_at, block.ends_at ].map { it.in_time_zone(Current.zone).day }
    ask_for "apply"
    Run.where(kind: "calendar_send").last.execute_now
    close block

    travel_to block.starts_at - 29.minutes
    assert_equal 16, Time.current.utc.day
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
    travel_to block.starts_at - 31.minutes
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
    assert_equal "15/12, 23:30", Event.where(action: "focus_removed").last.particulars["day"]
    get "/foco"
    assert_select "[data-focus-out=out]", text: /ter 15\/12, 23:30–00:30/
  end

  test "an agent that never saw the blocks is not asked, says so, and Brain forgets nothing" do
    close @one
    other = another_agent
    hides harness("claude-code")
    assert_skipped "1 ficou: o Outro Claude Code, que usa esta porta agora, nunca viu esse bloco na agenda, e a dele pode ser de outra conta."

    # It read the blocks of the other task: it is asked for those alone.
    close @two
    read = Doors::Attempt.find_by!(kind: "calendar_events")
    read.dup.update!(harness: other, report: read.report.merge("events" => read.report["events"].select { it["id"].in?(ids_of(blocks_of(@two))) }))
    assert_equal "2 blocos de tarefas fechadas tirados da agenda. 1 ficou: o Outro Claude Code, que usa esta porta agora, nunca viu esse bloco na agenda, e a dele pode ser de outra conta.", round

    hides other
    hides harness("claude-code"), false
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
  end

  test "another agent at the door halfway stops the round there" do
    close @one
    other = another_agent
    hides other
    after_the_look { hides(other, false); hides(harness("claude-code")) }
    assert_match "Nenhum bloco tirado da agenda. 1 ficou", round
    assert_equal [ LOOKS ], turns.map { it[:allowed].sort }

    hides other
    hides harness("claude-code"), false
    before_the_delete { hides(other, false); hides(harness("claude-code")) }
    assert_equal "O Brain pediu para tirar 1 bloco, não conseguiu conferir a agenda depois e não sabe se ele saiu. A próxima rodada que puder olhar a agenda confere, antes de pedir de novo.", assert_raises(Run::Failure) { round }.message
    assert_equal %w[ unknown ], Doors::Calendar::Removal.asked_out("focus").map(&:state)
  end

  test "all the blocks gone at once, and nothing else of Brain's there, is another account's calendar: Brain says so and forgets nothing" do
    @blocks.each { close it }
    his = events.dup
    events.clear
    said = with_connectors_alone { assert_raises(Run::Warning) { round }.message }
    assert_match(/\AO agente não achou na agenda nenhum dos 3 blocos .* pode ser de outra conta do Google/, said)
    assert_empty Event.where(action: "focus_removed")

    events.replace(his)
    with_connectors_alone { assert_equal "3 blocos de tarefas fechadas tirados da agenda.", round }
  end

  test "a block he deleted himself is known to be gone while another of Brain's is there" do
    close @one
    events.delete(ids_of(blocks_of(@one)).first)
    assert_equal "Nenhum bloco tirado da agenda.", round
    assert_empty listed
    assert_empty Event.where(action: "focus_removed"), "no round took it out"
  end

  test "the round he cancelled deletes nothing more" do
    close @one
    after_the_look { Run.where(kind: "auto_sync").last.update_columns(status: "cancelado") }
    assert_match "Nenhum bloco tirado da agenda. 1 ficou", round
    assert_equal [ LOOKS ], turns.map { it[:allowed].sort }
  end

  { "the door shut" => -> { calendar_door.turn_off }, "Foco off" => -> { Extension.find_by!(name: "focus").turn_off }, "his consent void" => -> { calendar_door.update_columns(declaration_fingerprint: "x") } }.each do |what, act|
    test "#{what} between the look and the delete: nothing is deleted" do
      close @one
      after_the_look { acting_as(:owner) { instance_exec(&act) } }
      assert_raises(Run::Failure) { round }
      assert_equal [ 3, [ LOOKS ] ], [ events.size, turns.map { it[:allowed].sort } ]
    end
  end

  test "the door shut after the delete and before the last look: he is not told that nothing was started" do
    @blocks.each { close it }
    on_the_delete { |answer| answer.tap { acting_as(:owner) { calendar_door.turn_off } } }
    assert_equal "O Brain pediu para tirar 3 blocos, não conseguiu conferir a agenda depois e não sabe quais saíram. A próxima rodada que puder olhar a agenda confere, antes de pedir de novo.", assert_raises(Run::Failure) { round }.message
    assert_empty events

    acting_as(:owner) { calendar_door.turn_on }
    assert_equal "Nenhum bloco tirado da agenda.", round, "all of them gone is what was asked for, and no other account's calendar"
    assert_equal 3, Event.where(action: "focus_removed").count
  end

  # The last look of a round that took the block out says nothing.
  SILENT = {
    "does not answer in time" => -> { FakeHarnessMachine::Result.new(ok: false, out: "", code: nil, timed_out: true) },
    "is cut with Brain" => -> { raise Interrupt },
    "says falhou" => -> { FakeHarnessMachine::Result.new(ok: true, out: JSON.generate({ type: "result", result: { status: "falhou" }.to_json }), code: 0, timed_out: false) } }.freeze
  # What takes the block off what the extension lists before the next round.
  OFF_THE_LIST = {
    "he reopens the task" => -> { reopen @one },
    "it is about to begin" => -> { travel_to @one.starts_at - 25.minutes },
    "its day is over" => -> { travel_to @one.starts_at + 2.days },
    "the task is not there any more" => -> { Task.where(code: @one.task).update_all(code: "TASK-9999") },
    "he reopens the task and makes another plan" => -> { reopen @one; acting_as(:owner) { Focus::Plan.make } } }.freeze

  SILENT.each do |how, silence|
    OFF_THE_LIST.each do |what, change|
      test "a block that left, when the last look #{how} and then #{what}, is recorded once by the next round" do
        close @one
        cut_the_last_look(&silence)
        assert_equal 2, events.size
        assert_empty Event.where(action: "focus_removed")

        instance_exec(&change)
        turns.clear
        assert_equal "Nenhum bloco tirado da agenda.", round
        assert_equal [ LOOKS ], turns.map { it[:allowed].sort }
        assert_equal [ @one.task, :undoable ], [ removed.particulars["task"], removed.undo_state ]
        assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
        assert_equal 1, Event.where(action: "focus_removed").count
      end
    end
  end

  test "a block asked for that did not leave, and is not to leave any more, is looked for once and stays" do
    close @one
    on_the_delete { raise Interrupt }
    before = events.deep_dup
    assert_raises(Interrupt) { round }
    events.replace(before)
    @bends = nil
    reopen @one
    turns.clear
    assert_match(/\ANenhum bloco tirado da agenda. 1 ficou: a tarefa foi reaberta/, round)
    assert_equal [ LOOKS ], turns.map { it[:allowed].sort }
    assert_equal before, events
    assert_empty Event.where(action: "focus_removed")
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
  end

  test "what the agent says it took out and did not, when no look follows, is still to leave, and the very next round takes it out" do
    close @one
    before = events.deep_dup
    cut_the_last_look(&SILENT.values.first)
    events.replace(before)
    assert_equal ids_of(blocks_of(@one)), listed.pluck("id")
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
    assert_equal :undoable, removed.undo_state
  end

  test "one still there, its task reopened, stays in a round that takes another out" do
    close @one
    before = events.deep_dup
    cut_the_last_look(&SILENT.values.first)
    events.replace(before)
    reopen @one
    close @two
    turns.clear
    assert_equal "2 blocos de tarefas fechadas tirados da agenda. 1 ficou: a tarefa foi reaberta, o bloco está para começar ou algo mudou no caminho.", round
    assert_equal ids_of(blocks_of(@one)), events.keys
    assert_equal 2, turns.second[:asked]["delete"].size
    assert_equal [ @two.task ], Event.where(action: "focus_removed").map { it.particulars["task"] }.uniq
  end

  test "one he restores as it was, while nobody knows its end and its task is closed, is taken out again, with a line and a Desfazer" do
    close @one
    before = events.deep_dup
    cut_the_last_look(&SILENT.values.first)
    events.replace(before)
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
    assert_equal :undoable, removed.undo_state
  end

  test "what nobody knows is looked for during 30 days, and then no more" do
    close @one
    cut_the_last_look(&SILENT.values.first)
    travel 29.days
    assert_equal %w[ unknown ], Doors::Calendar::Removal.asked_out("focus").map(&:state)
    travel 2.days
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
  end

  test "a look keeps to the days of the plans, and one that stopped short forgets nothing beyond it, nor says when the calendar was looked at" do
    from, to = [ "2026-12-17 09:00", "2026-12-17 10:00" ].map { Current.zone.parse(it) }
    title = "Foco: de outro Brain"
    put({ "title" => title, "start" => from.iso8601, "end" => to.iso8601, "description" => "TASK-0099\n#{Doors::Calendar.mark("PLAN-0099", title:, from:, to:)}" }, id: "outrobrain")
    copy = put(events[ids_of(blocks_of(@one)).first], id: "copiadele")
    known = -> { acting_as(:system) { Focus::Standing.new }.then { [ it.unrecorded.keys.sort, it.events.pluck("id").include?(copy) ] } }
    standing = -> { acting_as(:system) { Focus::Standing.new } }
    close @one
    cut_the_last_look(&SILENT.values.first)
    assert_equal [ [ copy, "outrobrain" ], true ], known.call

    reopen @one
    turns.clear
    assert_equal "Nenhum bloco tirado da agenda.", round
    assert_equal [ Current.time.beginning_of_day, standing.call.last_day ], turns.sole[:asked].values_at("from", "to").map { Time.iso8601(it) }
    assert_equal [ [ copy, "outrobrain" ], true ], known.call
    looked = standing.call.looked_at

    close @two
    travel 1.minute
    short = listed_payload.merge("to" => Current.time.end_of_day.iso8601)
    look = ->(by_id) { acting_as(:unattended) { Doors::AgentRun.unattended("focus", action: :remove_closed, payload: short, by_id:, look: true) } }
    assert_raises(Brain::Error::Validation) { look.([]) }
    assert_predicate look.(ids_of(blocks_of(@two))), :ok?
    assert_equal [ [ [ copy, "outrobrain" ], true ], looked ], [ known.call, standing.call.looked_at ]

    events.except!(copy, "outrobrain")
    round
    assert_equal [ [], false ], known.call
    assert_operator standing.call.looked_at, :>, looked
  end

  test "one he moved to another day after it was asked for is found there, and is his" do
    close @one
    id = ids_of(blocks_of(@one)).first
    block = events[id]
    cut_the_last_look(&SILENT.values.first)
    events[id] = block.merge("start" => (@one.starts_at + 9.days).iso8601, "end" => (@one.ends_at + 9.days).iso8601)
    reopen @one
    assert_equal "Nenhum bloco tirado da agenda. 1 ficou, porque alguém o mudou na agenda.", round
    assert_empty Event.where(action: "focus_removed")
    assert_operator events, :key?, id
  end

  test "the one looked for and those to take out go in one round, that one by its id, and only these are asked for" do
    monday = @two.starts_at.in_time_zone(Current.zone)
    close @two
    cut_the_last_look(&SILENT.values.first)

    travel_to monday.tomorrow.change(hour: 5)
    close @one
    turns.clear
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
    assert_equal [ LOOKS, DELETES, LOOKS ], turns.map { it[:allowed].sort }
    turns.values_at(0, 2).each do |look|
      from, to = look[:asked].values_at("from", "to").map { Time.iso8601(it) }
      assert_equal [ monday.tomorrow.beginning_of_day, true, 3 ], [ from, to >= @one.ends_at, look[:asked]["ids"].size ], "no day more of his calendar is listed"
    end
    assert_equal [ @one.starts_at ], turns.second[:asked]["delete"].map { Time.iso8601(it["start"]) }
    assert_equal [ @two.task, @two.task, @one.task ], Event.where(action: "focus_removed").order(:id).map { it.particulars["task"] }
  end

  test "the page promises a look only while a round can make it, and the block is recorded once one can" do
    acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
    close @one
    cut_the_last_look(&SILENT.values.first)
    reopen @one
    promised = -> { get "/foco"; css_select("[data-focus-sync-unknown]").map { [ it["data-focus-sync-unknown"], it.text[/A próxima rodada que enxergar a sua agenda confere|nenhuma rodada vai conferir/] ] } }
    follows, stays = [ [ "unknown", "A próxima rodada que enxergar a sua agenda confere" ] ], [ [ "unfollowed", "nenhuma rodada vai conferir" ] ]
    assert_equal follows, promised.call

    other = another_agent
    hides other
    { -> { Preference.current.change_auto_sync(remove_closed: false) } => -> { Preference.current.change_auto_sync(remove_closed: true) },
      -> { Preference.current.change_auto_sync(enabled: false) } => -> { Preference.current.change_auto_sync(enabled: true) },
      -> { calendar_door.turn_off } => -> { calendar_door.turn_on },
      -> { hides(harness("claude-code")) } => -> { hides(harness("claude-code"), false) },
      -> { hides(harness("claude-code")); hides(other, false) } => -> { hides(other); hides(harness("claude-code"), false) } }.each do |off, on|
      acting_as(:owner, &off)
      assert_equal stays, promised.call
      acting_as(:owner, &on)
      assert_equal follows, promised.call
    end

    round
    assert_empty promised.call
    assert_select "[data-focus-out=out]", 1
  end

  test "another agent that never saw the block does not look for it, and says that nobody knows yet" do
    close @one
    cut_the_last_look(&SILENT.values.first)
    another_agent
    hides harness("claude-code")
    said = "O Brain ainda não sabe se saiu 1 bloco que pediu para tirar: o Outro Claude Code, que usa esta porta agora, nunca viu esse bloco na agenda, e a dele pode ser de outra conta."
    assert_skipped said
    reopen @one
    assert_skipped said
    close @two
    assert_skipped "2 ficaram: o Outro Claude Code, que usa esta porta agora, nunca viu esses blocos na agenda, e a dele pode ser de outra conta. #{said}"
  end

  { "still to take out" => -> { }, "not to take out any more" => -> { reopen @one } }.each do |what, change|
    test "a calendar slow to forget: the last look finds the block, #{what}, and the next one does not" do
      @blocks.each { close it }
      reopen @two
      late_to_forget
      assert_raises(Run::Warning) { round }
      assert_empty Event.where(action: "focus_removed")
      assert_equal %w[ doubted ], Doors::Calendar::Removal.asked_out("focus").map(&:state)

      instance_exec(&change)
      assert_equal "Nenhum bloco tirado da agenda.", round
      assert_equal [ @one.task, true, :undoable ], [ removed.particulars["task"], removed.particulars["found"], removed.undo_state ], "he may have deleted it after the warning"
      get activity_path
      assert_select "[data-activity-what]", text: /ediu para tirar da agenda.*não o viu sair na hora/, count: 1
      assert_select "[data-activity-what]", text: /irou da agenda o bloco/, count: 0
      assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
    end
  end

  test "what the agent did not take out, though it said so, is settled by the second look: one he deletes later is his doing" do
    close @one
    id = ids_of(blocks_of(@one)).first
    before = events.deep_dup
    on_the_delete { |answer| answer.tap { events.replace(before) } }
    assert_raises(Run::Warning) { round }
    @bends = nil
    reopen @one
    assert_match "1 ficou: a tarefa foi reaberta", round
    assert_equal %w[ there ], Doors::Calendar::Removal.asked_out("focus").map(&:state)
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."

    events.delete(id)
    ask_for "apply"
    Run.where(kind: "calendar_send").last.execute_now
    assert_skipped "Nenhum bloco de tarefa fechada para tirar da agenda."
    assert_empty Event.where(action: "focus_removed")
  end

  test "one the last look finds changed is his, and when it goes later no round took it out" do
    close @one
    id = ids_of(blocks_of(@one)).first
    block = events[id]
    on_the_delete { |answer| answer.tap { events[id] = block.merge("location" => "Padaria") } }
    round
    @bends = nil
    assert_equal %w[ there ], Doors::Calendar::Removal.asked_out("focus").map(&:state)
    events.delete(id)
    close @two
    round
    assert_equal [ @two.task ], Event.where(action: "focus_removed").map { it.particulars["task"] }.uniq
  end

  # P6-10: the card and the door promised "na próxima rodada" from the start, while no round had his connector.
  test "while a round has no connector, neither the card nor the door promises that a block leaves by itself, and both name the button that takes it out" do
    not_yet = /numa rodada do Auto-sync, o Brain ainda não libera o conector do Google para o agente/
    said = -> { [ (get "/foco"; css_select("[data-focus-sync-waiting]").text.squish), (get settings_doors_path(porta: "focus"); css_select("[data-door-detail=focus]").text.squish), DoorSetting.find_by!(door: "focus").purpose ] }

    assert_equal "Nenhum bloco de tarefa fechada na sua agenda.", said.().first, "nothing waits, so nothing is said of rounds"
    close @one
    assert_match(/\A1 bloco de tarefa fechada ainda está na sua agenda\. .* ele pode não sair sozinho\. Para tirar agora, use Atualizar a agenda\.\z/, said.().first)
    @blocks.each { close it }
    assert_match(/\A3 blocos .* eles podem não sair sozinhos\./, said.().first)
    said.().each do |words|
      assert_match not_yet, words
      assert_match "use Atualizar a agenda", words
      assert_no_match(/na próxima rodada/, words)
    end
    get "/foco"
    assert_select "[data-command=focus-apply]", text: "Atualizar a agenda"

    acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: false) }
    assert_match(/\ADesligado: o Auto-sync não mexe na sua agenda\. 3 blocos/, said.().first)
    acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: true) }

    with_connectors_alone do
      card, *door = said.()
      assert_match(/3 blocos .* saem na próxima rodada do Auto-sync, se ele estiver ligado na Rotina/, card)
      [ card, *door ].each { assert_no_match not_yet, it }
      door.each { assert_match "o Auto-sync tira sozinho os blocos futuros de tarefas que você fechou, com Desfazer, e isso você desliga no Foco.", it }
    end
  end

  test "while no look finds any of Brain's events, the card does not say that the blocks are there, and names the button that settles it" do
    with_connectors_alone do
      @blocks.each { close it }
      his = events.dup
      events.clear
      assert_match "quando você usar Atualizar a agenda, no Foco.", assert_raises(Run::Warning) { round }.message
      [ true, false ].each do |on|
        acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: on) }
        get "/foco"
        assert_select "[data-focus-sync-waiting]", text: /não achou nela os 3 blocos de tarefas fechadas.*quando você usar Atualizar a agenda\.\z/m
        assert_select "[data-command=focus-apply]", text: "Atualizar a agenda"
      end

      acting_as(:owner) { Preference.current.change_auto_sync(remove_closed: true) }
      @harness_machine.answer.then do |calendar|
        @harness_machine.answer = ->(_call) { SILENT.values.first.call }
        assert_raises(Run::Failure) { round }
        @harness_machine.answer = calendar
      end
      get "/foco"
      assert_select "[data-focus-sync-waiting]", text: /não achou nela/

      @blocks.each { reopen it }
      get "/foco"
      assert_select "[data-focus-sync-waiting]", text: "Nenhum bloco de tarefa fechada na sua agenda."
      @blocks.each { close it }

      events.replace(his)
      after_the_look { Run.where(kind: "auto_sync").last.update_columns(status: "cancelado") }
      round
      get "/foco"
      assert_select "[data-focus-sync-waiting]", text: /3 blocos de tarefas fechadas ainda estão na sua agenda/

      events.clear
      ask_for "apply"
      Run.where(kind: "calendar_send").last.execute_now
      get "/foco"
      assert_select "[data-focus-sync-waiting]", text: "Nenhum bloco de tarefa fechada na sua agenda."
    end
  end

  test "of two rounds at once, one asks: the other finds the calendar taken, or nothing left" do
    close @one
    said = nil
    after_the_look { said = assert_raises(Run::Skipped) { round }.message }
    round
    assert_match "ainda está com a sua agenda", said
    assert_equal 1, turns.count { it[:allowed].include?("delete_event") }

    close @two
    turns.clear
    just_after(Doors::Calendar::Sending, :refuse_unready) { said = round }
    assert_equal "Nenhum bloco de tarefa fechada para tirar da agenda.", assert_raises(Run::Skipped) { round }.message
    assert_equal [ "2 blocos de tarefas fechadas tirados da agenda.", 1 ], [ said, turns.count { it[:allowed].include?("delete_event") } ]
    assert_equal 3, Event.where(action: "focus_removed").count
  end

  test "another process that takes the calendar first keeps this one from asking anything, until it ends" do
    close @one
    ready, tell = IO.pipe
    holder = nil
    just_after(Doors::Calendar::Sending, :refuse_unready) do
      holder = fork { Original::MoveLock.take(Doors::Calendar::Sending::LOCK) && tell.write("x") && sleep }
      ready.read(1)
    end
    assert_skipped "Outro trabalho está com a agenda, ou espera para mexer nela. O que houver para tirar fica para a próxima rodada."

    Process.kill(:KILL, holder)
    Process.wait(holder)
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", round
  end

  test "a whole round does it in its own step, and the rest of the round goes on" do
    close @one
    stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]")
    calendar = @harness_machine.answer
    @harness_machine.answer = ->(call) { call.argv.any? { it.match?(/__(list_events|delete_event)\z/) } ? calendar.call(call) : FakeHarnessMachine::Result.new(ok: false, out: "", code: 1, timed_out: false) }
    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)

    assert_equal [ "feito", "1 bloco de tarefa fechada tirado da agenda." ], run.steps.find_by!(key: "focus").then { [ it.state, it.message ] }
    assert_equal 1, Event.where(action: "focus_removed").count
    assert run.steps.find_by!(key: "brief").done?
  end

  private
    # What the doors may not work beside, as Doors::Apart says it: nothing, or this.
    def trouble_is(trouble) = Doors::Apart.define_singleton_method(:trouble) { trouble }

    def assert_skipped(words)
      asked = turns.size
      error = assert_raises(Run::Skipped) { round }
      words.is_a?(Regexp) ? assert_match(words, error.message) : assert_equal(words, error.message)
      assert_equal asked, turns.size, "no agent is asked for anything"
    end

    # Changes what the agent answers of the turn that deletes, once it did it.
    def on_the_delete(&) = self.bends = ->(answer) { turns.last[:allowed].include?("delete_event") ? yield(answer) : answer }

    # What happens while the agent of that turn starts, after Brain judged for the last time.
    def before_the_delete(&change)
      calendar = @harness_machine.answer
      @harness_machine.answer = lambda do |call|
        change = change.call && nil if change && call.argv.any? { it.match?(/__delete_event\z/) }
        calendar.call(call)
      end
    end

    # A round whose look after the delete ends as `silence` says.
    def cut_the_last_look(&silence)
      calendar, before = @harness_machine.answer, turns.size
      @harness_machine.answer = ->(call) { turns.size >= before + 2 ? instance_exec(&silence) : calendar.call(call) }
      assert_raises(Run::Failure, Interrupt) { round }
    ensure
      @harness_machine.answer = calendar
    end

    # The look after the delete still finds what is not there any more.
    def late_to_forget
      calendar, before, asked = @harness_machine.answer, events.deep_dup, turns.size
      @harness_machine.answer = lambda do |call|
        next calendar.call(call) if turns.size != asked + 2

        now = events.dup
        events.replace(before)
        calendar.call(call).tap { events.replace(now) }
      end
    end

    # Every block goes in a turn of its own.
    def one_at_a_time
      fits = Doors::AgentRun.method(:fits?)
      Doors::AgentRun.define_singleton_method(:fits?) { |payload, kind: payload["kind"]| kind == "calendar_removal" ? payload["delete"].one? : fits.call(payload, kind:) }
      yield
    ensure
      Doors::AgentRun.define_singleton_method(:fits?, fits)
    end

    def harness(slug) = Harness.find_by!(slug:)

    def another_agent
      Harness.create!(harness("claude-code").attributes.except("id", "slug", "name").merge("slug" => "outro-claude", "name" => "Outro Claude Code"))
    end

    # Its connection to Brain gone, and so no agent for the doors, or back.
    def hides(harness, away = true)
      harness.update_columns(%i[ mcp_registered cli_installed skill_installed hook_installed ].index_with(!away))
    end

    def after_the_look(&change)
      calendar = @harness_machine.answer
      @harness_machine.answer = ->(call) { calendar.call(call).tap { change&.call; change = nil } }
    end

    def send_the_plan
      ask_for "apply"
      Run.where(kind: "calendar_send").last.execute_now
      assert_equal @plan.blocks.size, events.size
    end

    def ask_for(act)
      params = { "code" => @plan.code, "seal" => @plan.reload.digest }
      get dev_session_path
      headers = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/foco" }
      post "/focus/#{act}", params:, headers: headers
      post "/focus/#{act}", params: params.merge(gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] }), headers: headers
      assert_response :see_other
    end

    def close(block) = Task.find_by!(code: block.task).update_columns(status: "fechada")
    def reopen(block) = Task.find_by!(code: block.task).update_columns(status: "aberta")
    def listed_payload = acting_as(:system) { Focus::Delivery.closing.payload }
    def listed = acting_as(:system) { Focus::Standing.new.closed }
    def removed = Event.where(action: "focus_removed").sole
    def blocks_of(block) = @blocks.select { it.task == block.task }
    def ids_of(blocks) = blocks.map { |block| events.find { |_, event| Time.iso8601(event["start"]) == block.starts_at }.first }
end

require "test_helper"

# The plan on his calendar (P6-02e, spec/06 §3): it goes there with his yes to those very events, in person or relayed in his words,
# and comes out the same way. What stands there is worked out from what his agent read back. The agent and the calendar are fake.
class FocusCalendarTest < ActionDispatch::IntegrationTest
  include MachineZone, FakeCalendar

  setup :let_agents_bring_all

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/foco" }.freeze

  setup do
    travel_to Current.zone.parse("2026-12-14 12:00")
    open_the_calendar
    Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
    @plan = acting_as(:owner) { Focus::Plan.make }
  end

  test "puts the plan there with his yes to those very events, which he reads first, and takes them out with another" do
    ask "apply"
    assert_response :unprocessable_content
    assert_match "Entra em 14/12/2026, das 22:00 às 23:30", response.body
    assert_match titles.first, response.body
    assert_empty Run.where(kind: "calendar_send")
    accept "apply"
    assert_equal @plan.blocks.map { [ it.starts_at, it.ends_at ] }, times
    assert_equal [ "all", 3, 3 ], on_calendar.values_at("state", "ahead", "there")
    assert_equal %w[ create_event get_event list_events ], turns.last[:allowed].sort
    assert_select_page "[data-focus-calendar=all] [data-focus-there]", /O seu agente diz que todos os blocos que ainda vêm estão na sua agenda.*só o que o seu agente conta, e ele olhou pela última vez em 14\/12, 12:00/m
    assert_select "[data-command=focus-apply]", text: "Conferir e repor"

    put event("Reunião", "2026-12-15 08:15", "2026-12-15 08:45").merge("description" => "Pauta"), id: "dosocio"
    ask "remove"
    assert_match "Sai de 15/12/2026", response.body
    accept "remove"
    assert_equal %w[ dosocio ], events.keys
    assert_equal "none", on_calendar["state"]
    assert_equal %w[ focus_sent focus_cleared ], @plan.events.where("action LIKE 'focus_%'").order(:id).pluck(:action).last(2)
  end

  test "a move after his yes asks again, before it left and after, and the calendar ends as the plan is" do
    ask "apply"
    accept "apply", run: false
    move 1, "22:15", "23:15"
    Run.last.execute_now
    assert_equal "falhou", Run.last.status
    assert_equal "O plano #{@plan.code} mudou desde que você o viu: nada foi à agenda. Veja como ele está agora e aprove de novo.", Run.last.steps.sole.message
    assert_empty events

    ask "apply"
    accept "apply"
    move 1, "22:30", "23:30"
    assert_equal [ "part", 2, 1 ], on_calendar.values_at("state", "there", "others")
    assert_equal 3, events.size, "a move writes nothing there"
    assert_select_page "[data-focus-there]", /2 de 3 blocos deste plano estão.*pôs lá 1 bloco que não é deste plano/m

    ask "apply"
    accept "apply"
    assert_equal @plan.reload.blocks.map { [ it.starts_at, it.ends_at ] }, times
    assert_equal [ "all", 0 ], on_calendar.values_at("state", "others")
  end

  test "refuses a yes to the plan as he no longer sees it, and to one that is not the plan of now" do
    seal = @plan.digest
    move 1, "22:15", "23:15"
    ask "apply", seal: seal
    assert_match "mudou desde que você o viu", response.body
    assert_no_match "gate[ticket]", response.body

    acting_as(:owner) { @plan.withdraw }
    ask "apply", seal: @plan.reload.digest
    assert_match "não é mais o plano de agora", response.body
    assert_no_match "gate[ticket]", response.body
  end

  test "takes a relay with his literal words and the digest of what he saw, and no agent alone nor an unattended one" do
    %w[ apply remove ].each do |act|
      digest, sent = on_calendar.dig(act, "digest"), Run.where(kind: "calendar_send").count
      { agent: "gate_required", unattended: "forbidden_presence" }.each do |presence, code|
        assert_equal code, call_as(presence, act, digest:).dig("error", "code"), "#{act} #{presence}"
      end
      assert_equal "gate_required", call_as(:agent, act, digest:, quote: "pode ser").dig("error", "code")
      assert_match "Mostre ao dono", call_as(:agent, act, quote: "aprovo").dig("error", "message")
      assert_match "Mostre ao dono", call_as(:agent, act, digest: "0" * 64, quote: "aprovo").dig("error", "message")
      assert_equal sent, Run.where(kind: "calendar_send").count

      run = Run.find(call_as(:agent, act, digest:, quote: "Aprovo").dig("data", "run"))
      assert_equal "Aprovo", run.quote
      run.execute_now
      assert_equal "concluido", run.reload.status
    end
    assert_empty events
  end

  test "what a run that stopped halfway wrote is known, and going on makes no second copy" do
    stops_after 1
    ask "apply"
    accept "apply"
    assert_equal [ "falhou", 1 ], [ Run.last.status, events.size ]
    assert_match "Gravados: 1 de 3", Run.last.steps.sole.message
    assert_equal [ "part", 1 ], on_calendar.values_at("state", "there")
    assert_select_page "[data-focus-last]", /Gravados: 1 de 3/
    assert_equal titles.last(2), on_calendar["unsure"].pluck("title")
    assert_select "[data-focus-unsure]", /pediu 2 blocos ao agente e não sabe se eles entraram/
    assert_select "[data-focus-unsure] li", 2

    ask "apply"
    assert_match "O Brain já pediu este e não sabe se ele entrou", response.body
    accept "apply"
    assert_equal [ [], titles.first(1) ], on_calendar.values_at("unsure", "found").map { it.pluck("title") }
    assert_equal @plan.blocks.map { [ it.starts_at, it.ends_at ] }, times
  end

  test "a send this computer cut says nobody knows what got there, and the next yes finds it" do
    self.dies = 2
    ask "apply"
    assert_raises(Interrupt) { accept "apply" }
    self.dies = nil
    assert_equal 2, events.size
    assert_select_page "[data-focus-last]", /parou no meio.*olhar a agenda de novo/m
    assert_equal [ "unknown", titles ], [ on_calendar["state"], on_calendar["unsure"].pluck("title") ]
    assert_select "[data-focus-there]", /O Brain não sabe se há algum bloco deste plano na sua agenda/
    assert_select "[data-command=focus-apply]", "Pôr na agenda"
    assert_equal lines_of(@plan.blocks), css_select("[data-focus-unsure] li").map { it.text.squish }

    ask "apply"
    accept "apply"
    assert_equal @plan.blocks.map { [ it.starts_at, it.ends_at ] }, times
    assert_equal [ "all", [], 2 ], [ *on_calendar.values_at("state", "unsure"), on_calendar["found"].size ]
    assert_select_page "[data-focus-found]", /Este Brain não tem registro de ter gravado 2 deles.*só você os tira/m
    assert_equal lines_of(@plan.blocks.first(2)), css_select("[data-focus-found] li").map { it.text.squish }
  end

  test "names what a cut send asked for after its plan is gone, until its time comes" do
    self.dies = 0
    ask "apply"
    assert_raises(Interrupt) { accept "apply" }
    self.dies = nil
    named = lines_of(@plan.blocks)
    acting_as(:owner) { @plan.withdraw }
    assert_select_page "[data-focus-unsure]", /pediu 3 blocos/
    assert_equal named, css_select("[data-focus-unsure] li").map { it.text.squish }

    acting_as(:owner) { tasks(:forno).update!(effort_minutes: 60) }
    @plan = acting_as(:owner) { Focus::Plan.make }
    assert_equal [ "none", 3 ], [ on_calendar["state"], on_calendar["unsure"].size ], "this one was never asked for"
    travel_to Current.zone.parse("2026-12-14 22:30")
    assert_equal 2, on_calendar["unsure"].size
  end

  test "a stopped send is not taken up again after a later yes" do
    stops_after 1
    ask "apply"
    accept "apply"
    stopped = Run.where(kind: "calendar_send").last
    %w[ apply remove ].each { ask(it) && accept(it) }
    assert_equal 1, events.size, "the one nobody recorded is his to take out"

    acting_as(:owner) { stopped.reload.retry }
    stopped.reload.execute_now
    assert_match "outro envio depois deste", stopped.reload.steps.sole.message
    assert_equal 1, events.size
  end

  test "a copy he drags to another day is his, and the block it was copied from stays Brain's and stays there" do
    put_there
    original = events.keys.first
    put events[original].merge("start" => "2026-12-17T19:00:00-03:00", "end" => "2026-12-17T20:30:00-03:00"), id: "copiaarrastada"
    before = events.deep_dup
    2.times do |time|
      assert_equal [ [ "copiaarrastada", titles.first, "2026-12-17T19:00:00-03:00" ] ], on_calendar["strays"].map { it.values_at("id", "title", "start") } if time == 1
      ask "apply"
      assert_no_match "Sai de", response.body
      accept "apply"
      assert_equal [ before, "all", 3, 0, 0 ], [ events, *on_calendar.values_at("state", "there", "changed_by_owner", "others") ]
    end

    ask "remove"
    accept "remove"
    assert_equal %w[ copiaarrastada ], events.keys
  end

  test "a block he changed that Brain did not record is counted as his, and not named again" do
    Focus::CalendarFile.new(@plan).entries.each { put it.to_h }
    moved = { "start" => "2026-12-17T19:00:00-03:00", "end" => "2026-12-17T20:30:00-03:00" }
    events.values.first.merge!(moved)
    ask "apply"
    accept "apply"
    assert_equal [ 1, 2, [] ], on_calendar.values_at("changed_by_owner", "there", "strays")
  end

  test "of a block and its copy, both changed, only the copy is named" do
    put_there
    moved, wrote = { "start" => "2026-12-17T19:00:00-03:00", "end" => "2026-12-17T20:30:00-03:00" }, events.keys.first
    put events[wrote].merge(moved), id: "acopia"
    events[wrote].merge!(moved)
    self.bends = ->(document) { document.merge(events: document[:events].sort_by { it["id"] == "acopia" ? 0 : 1 }) }
    ask "apply"
    accept "apply"
    assert_equal [ 1, %w[ acopia ] ], [ on_calendar["changed_by_owner"], on_calendar["strays"].pluck("id") ]
  end

  test "leaves what he changed there, and neither writes that block again nor takes it out" do
    put_there
    events.values.first["attendees"] = [ { "email" => "marina-demo@example.com" } ]
    ask "remove"
    accept "remove"
    assert_equal [ "marina-demo@example.com" ], events.values.sole["attendees"].pluck("email")
    assert_match "um evento ficou de fora".upcase_first, Run.last.steps.sole.message

    assert_equal [ 0, 1 ], on_calendar.values_at("there", "changed_by_owner")
    ask "apply"
    accept "apply"
    assert_equal 3, events.size
    assert_select_page "[data-focus-there]", /Você mudou 1 deles/
  end

  test "one whose mark he took away is his too, and no later send writes that block beside it" do
    put_there
    events.values.first["description"] = "minhas notas"
    ask "apply"
    accept "apply"
    assert_equal [ 2, 1 ], on_calendar.values_at("there", "changed_by_owner")

    move 3, "10:00", "11:30"
    ask "apply"
    assert_no_match "Entra em 14/12/2026", response.body
    accept "apply"
    assert_equal [ 3, 1 ], [ events.size, events.values.count { it["description"] == "minhas notas" } ]
  end

  test "says what Brain put there and when it last looked, and a look with his yes puts back what he deleted" do
    put_there
    gone = events.keys.first
    events.delete(gone)
    travel 1.hour
    assert_equal [ "all", 3, 1.hour.ago ], [ *on_calendar.values_at("state", "there"), Time.iso8601(on_calendar["looked_at"]) ], "nobody knows yet"
    assert_empty waiting

    ask "apply"
    assert_match "Fica em 14/12/2026, das 22:00 às 23:30", response.body
    assert_match gone, response.body
    assert_match "Se não estiver mais lá, entra de novo", response.body
    accept "apply"
    assert_equal @plan.blocks.map { [ it.starts_at, it.ends_at ] }, times
    assert_equal 1, turns.last[:asked]["create"].size
    assert_equal [ "all", 0, Time.current ], [ *on_calendar.values_at("state", "others"), Time.iso8601(on_calendar["looked_at"]) ]

    ask "apply"
    accept "apply"
    assert_equal 3, events.size, "a look that finds them all writes nothing"
    assert_equal %w[ list_events get_event ], turns.last[:allowed]
  end

  test "a file he imported before is not put there twice, and what Brain never wrote is his to take out" do
    Focus::CalendarFile.new(@plan).entries.each { put it.to_h }
    ask "apply"
    accept "apply"
    assert_equal @plan.blocks.map { [ it.starts_at, it.ends_at ] }, times
    assert_equal [ "all", 3, 3, [], [] ], on_calendar.values_at("state", "there", "found", "plans", "strays").then { |state, there, found, *rest| [ state, there, found.size, *rest ] }
    assert_match "Não há nenhum bloco deste plano", on_calendar.dig("remove", "trouble")

    old = events.keys.first
    move 1, "22:15", "23:15"
    ask "apply"
    assert_no_match "Sai de", response.body
    accept "apply"
    assert_equal [ 4, [ old ] ], [ events.size, on_calendar["strays"].pluck("id") ]
    assert_select_page "[data-focus-strays]", /1 evento da sua agenda leva a marca do Brain, mas este Brain não tem registro de ter gravado.*apague você.*14\/12.*22:00–23:30: #{Regexp.escape(titles.first)}/m
    assert_empty waiting

    events.delete(old)
    ask "apply"
    accept "apply"
    assert_empty on_calendar["strays"]
  end

  test "names every event with the mark that this Brain has no record of: a file of an older plan, another Brain's, those of a Brain brought back older" do
    entries = Focus::CalendarFile.new(@plan).entries
    imported, named = entries.map { put it.to_h }, lines_of(@plan.blocks)
    acting_as(:owner) { tasks(:forno).update!(effort_minutes: 60) }
    old, @plan = @plan, acting_as(:owner) { Focus::Plan.make }
    same_code = put event("Foco: Outro dia", "2026-12-16 11:00", "2026-12-16 12:00", code: @plan.code), id: "maisantigo"
    other = put event("Foco: \u202EOutro", "2026-12-16 09:00", "2026-12-16 10:00", code: "FOCUS-0009"), id: "doutrobrain"
    put_there_beside 5

    assert_not_equal old, @plan
    assert_equal [ *imported, other, same_code ], on_calendar["strays"].pluck("id")
    assert_equal [ "all", 0, 0, [] ], on_calendar.values_at("state", "changed_by_owner", "others", "found")
    assert_select_page "[data-focus-strays]", /5 eventos da sua agenda levam a marca do Brain, mas este Brain não tem registro/
    assert_equal [ *named, "qua 16/12, 09:00–10:00: Foco: Outro", "qua 16/12, 11:00–12:00: Foco: Outro dia" ], css_select("[data-focus-strays] li").map { it.text.squish }

    # The same calendar, looked at by a Brain that has nothing of what it did there.
    Doors::Attempt.delete_all
    ask "apply"
    accept "apply"
    assert_equal [ @plan.blocks.size, 5, [] ], [ on_calendar["found"].size, on_calendar["strays"].size, on_calendar["plans"] ], "what it finds as its plan has it is named too"
  end

  test "says of what he changed there only what was seen: another title, a whole day, a time that has come" do
    copies = { "outrotitulo" => { "title" => "Reunião com a contadora" }, "diatodo" => { "start" => "2026-12-17", "end" => "2026-12-18" } }
    put_there
    copies.each { |id, his| put events.values.first.merge(his), id: }
    put events.values.first.merge("start" => "2026-12-14T09:00:00-03:00", "end" => "2026-12-14T10:00:00-03:00"), id: "jafoi"
    self.bends = ->(document) { document.merge(events: document[:events] + [ read(events.keys.first).merge("id" => "semhora", "start" => "amanhã") ], marked: document[:marked] + 1) }
    ask "apply"
    accept "apply"

    assert_select_page "[data-focus-strays]", /3 eventos/
    lines = css_select("[data-focus-strays] li").map { it.text.squish }
    assert_equal [ "qui 17/12, o dia todo: #{titles.first}", "seg 14/12, 22:00–23:30: com outro título" ], lines.grep(/dia todo|outro título/).sort
    assert_includes lines, "sem um horário que o Brain entenda: #{titles.first}"
    assert_select "[data-focus-strays]", /Outro, que também leva a marca, já começou ou passou/
    assert_no_match "Reunião com a contadora", Doors::Attempt.pluck(:report).to_json, "his own words are not kept"
  end

  test "an event Brain recorded and he put on another day is his, and no stray, long after its send" do
    put_there
    id = events.keys.first
    events[id].merge!("start" => "2026-12-29T19:00:00-03:00", "end" => "2026-12-29T20:30:00-03:00")
    travel_to Current.zone.parse("2026-12-28 07:00")
    @plan = acting_as(:owner) { tasks(:forno).update!(due_on: "2026-12-31", effort_minutes: 60) && Focus::Plan.make }
    ask "apply"
    accept "apply"
    assert_includes events, id
    assert_empty on_calendar["strays"]
  end

  test "what a look got wrong costs him nothing Brain did not write" do
    put event("Reunião", "2026-12-15 15:00", "2026-12-15 16:00").merge("description" => "Pauta"), id: "dosocio"
    self.bends = ->(document) { turns.last[:asked].key?("ids") ? document.merge(events: document[:events] + document[:events].first(1).map { it.merge("id" => "dosocio") }) : document }
    2.times { ask("apply") && accept("apply") }
    ask "remove"
    assert_no_match "dosocio", response.body
    accept "remove"
    assert_equal %w[ dosocio ], events.keys
    assert_equal [ 1, %w[ dosocio ] ], [ on_calendar["there"], on_calendar["found"].pluck("id") ], "it is said as one Brain did not record"
  end

  test "blocks Brain wrote twice, by a look that missed them, come out again once a look finds them" do
    put_there
    self.bends = ->(document) { asked = turns.last[:asked]; asked.key?("ids") ? document.merge(events: [], gone: asked["ids"], marked: 0) : document }
    ask "apply"
    accept "apply"
    assert_equal [ 6, "aviso" ], [ events.size, Run.last.steps.sole.state ]
    assert_match "contou na agenda 6 eventos com a marca do Brain, e o Brain esperava 3", Run.last.steps.sole.message
    self.bends = nil

    2.times { ask("apply") && accept("apply") }
    assert_equal @plan.blocks.map { [ it.starts_at, it.ends_at ] }, times
  end

  test "a whole week of the shortest blocks goes in, is replaced and comes out, each with one yes" do
    full_week
    put_there
    assert_equal 42, events.size
    old = @plan

    acting_as(:owner) { Shift.update_all(start_time: "09:00", end_time: "19:00") }
    @plan = acting_as(:owner) { Focus::Plan.make }
    assert_equal [ 42, false ], [ @plan.blocks.size, @plan == old ]
    assert_equal @plan.code, waiting.sole.code
    assert_select_page "[data-command=focus-apply]", /Atualizar a agenda/
    assert_select "[data-command=focus-remove]"
    assert_select "[data-focus-trouble]", 0
    ask "apply"
    accept "apply"
    assert_equal [ "concluido", @plan.blocks.map { [ it.starts_at, it.ends_at ] } ], [ Run.last.status, times ]
    assert(events.values.all? { it["description"].include?("brain:#{@plan.code} ") })

    ask "remove"
    accept "remove"
    assert_empty events
  end

  test "what keeps one send from leaving does not hide the other" do
    put_there
    move 1, "22:15", "23:15"
    original = Brain::Extensions::Calendar.method(:trouble)
    Brain::Extensions::Calendar.define_singleton_method(:trouble) { |_door, payload| "Este não sai agora." if payload["create"].any? }
    assert_select_page "[data-focus-trouble]", /Este não sai agora/
    assert_select "[data-command=focus-apply]", 0
    assert_select "[data-command=focus-remove]"
  ensure
    Brain::Extensions::Calendar.define_singleton_method(:trouble, original) if original
  end

  test "takes out only this plan's, and a new plan takes the place of the old one's" do
    put_there
    old = @plan
    acting_as(:owner) { tasks(:forno).update!(effort_minutes: 60) }
    @plan = acting_as(:owner) { Focus::Plan.make }
    assert_not_equal old, @plan
    assert_empty on_calendar.dig("remove", "payload", "delete")
    assert_equal [ old.code ], on_calendar["plans"]
    assert_select_page "[data-command=focus-remove]", /Tirar da agenda o #{old.code}/

    ask "apply"
    accept "apply"
    assert_equal @plan.blocks.map { [ it.starts_at, it.ends_at ] }, times
    assert(events.values.all? { it["description"].include?("brain:#{@plan.code} ") })

    acting_as(:owner) { @plan.withdraw }
    ask "remove", plan: old.code
    assert_match "Não há nenhum bloco deste plano", response.body
    assert_equal @plan.blocks.size, events.size
  end

  test "does not touch a block that has begun, nor one that is over" do
    put_there
    travel_to Current.zone.parse("2026-12-14 22:30")
    ask "remove"
    assert_no_match "Sai de 14/12/2026", response.body
    assert_match "Sai de 15/12/2026", response.body
    accept "remove"
    assert_equal [ Current.zone.parse("2026-12-14 22:00") ], times.map(&:first)
  end

  test "names the second copy he made of a block, and leaves it to him" do
    put_there
    copy = put events.values.last.dup, id: "copiademais"
    2.times { ask("apply") && accept("apply") }
    assert_equal [ 4, [ copy ], "all", 3 ], [ events.size, on_calendar["strays"].pluck("id"), *on_calendar.values_at("state", "there") ]

    ask "remove"
    accept "remove"
    assert_equal [ copy ], events.keys
    acting_as(:owner) { @plan.withdraw }
    assert_select_page "[data-focus-strays] li", /22:00|08:/
    assert_select "[data-focus-strays]", /A lista só muda quando o seu agente olhar a agenda de novo, no próximo envio/
    assert_select "[data-command=focus-apply], [data-command=focus-remove]", 0
  end

  test "says plainly that the door is off, or that there is no agent, before any yes" do
    acting_as(:owner) { calendar_door.turn_off }
    ask "apply"
    assert_match "ligue-a em Portas", response.body
    assert_no_match "gate[ticket]", response.body
    assert_select_page "[data-focus-trouble]", /ligue-a em Portas/
    assert_select "[data-command=focus-apply]", 0
    assert_select "[data-command=focus-file]"
    assert_empty waiting

    acting_as(:owner) { calendar_door.turn_on }
    acting_as(:owner) { Harness.find_each(&:disconnect) }
    assert_select_page "[data-focus-trouble]", /Nenhum agente conectado/
    assert_match "Nenhum agente conectado", on_calendar.dig("apply", "trouble")
  end

  test "waits for him in Revisão, whole, until the calendar is as the plan" do
    item = waiting.sole
    assert_equal [ @plan.code, true, false, "door_page" ], [ item.code, item.door, item.batch_acceptable, item.rule ]
    assert_match titles.first, item.effect
    get dev_session_path
    get "/revisao"
    assert_select "[data-review='#{@plan.code}'] a[href='/foco/#{@plan.code}']"
    get "/foco/#{@plan.code}"
    assert_select "[data-command=focus-apply]"

    put_there
    assert_empty waiting
  end

  test "says that a send is on its way, and starts no other beside it" do
    ask "apply"
    accept "apply", run: false
    assert_select_page "[data-focus-sending]", /está com a sua agenda agora/
    assert_select "[data-command=focus-apply], [data-command=focus-remove]", 0
    ask "apply"
    assert_match "em andamento", response.body
    assert_no_match "gate[ticket]", response.body
  end

  private
    def ask(act, plan: @plan.code, seal: @plan.digest)
      get dev_session_path
      @asked = act == "apply" ? { code: plan, seal: } : { code: plan }
      post "/focus/#{act}", params: @asked, headers: PAGE
    end

    def accept(act, run: true)
      ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
      post "/focus/#{act}", params: @asked.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind: "calendar_send").last.execute_now if run
    end

    # Every day of the week with six blocks of half an hour, the most the planner makes, and titles of a common length.
    def full_week
      travel_to Current.zone.parse("2026-12-14 07:00")
      acting_as(:owner) { Shift.delete_all && (1..7).each { |day| Shift.create!(weekday: day, start_time: "08:00", end_time: "18:00") } }
      Task.where.not(code: "TASK-0901").update_all(effort_minutes: nil)
      tasks(:forno).update_columns(title: "Revisar o contrato da reforma com o empreiteiro e a contadora", effort_minutes: 30, due_on: "2026-12-20")
      same = tasks(:forno).attributes.except("id", "code", "position")
      Task.insert_all!((1..41).map { |number| same.merge("code" => "TASK-08#{number.to_s.rjust(2, "0")}", "title" => "#{same["title"]}, item #{number}") })
      @plan = acting_as(:owner) { Focus::Plan.make }
      assert_equal 42, @plan.blocks.size
    end

    def put_there
      ask "apply"
      accept "apply"
      assert_equal @plan.blocks.size, events.size
    end

    def put_there_beside(others)
      ask "apply"
      accept "apply"
      assert_equal @plan.blocks.size + others, events.size
    end

    # Each block as the page's lists have it.
    def lines_of(blocks)
      names = Brain::Extensions::Tasks.find(blocks.map(&:task))
      blocks.map do |block|
        from, to = [ block.starts_at, block.ends_at ].map { it.in_time_zone(Current.zone) }
        "#{%w[ dom seg ter qua qui sex sáb ][from.wday]} #{from.strftime("%d/%m, %H:%M")}–#{to.strftime("%H:%M")}: Foco: #{names[block.task].title}"
      end
    end

    def move(number, from, to)
      block = @plan.blocks.find { it.number == number }
      day = block.starts_at.in_time_zone(Current.zone).to_date
      acting_as(:owner) { @plan.move(number, seal: @plan.digest, starts_at: Current.zone.parse("#{day} #{from}"), ends_at: Current.zone.parse("#{day} #{to}")) }
    end

    def times = events.values.map { |event| event.values_at("start", "end").map { Time.iso8601(it) } }.sort
    def titles = Focus::Entry.ahead(@plan, Time.current).map(&:title)
    def on_calendar = Focus::ShowPlan.of(@plan.reload)["on_calendar"]
    def waiting = ReviewQueue.new(kind: "focus_plan").items

    def assert_select_page(selector, text)
      get dev_session_path
      get "/foco"
      assert_select selector, text:
    end

    def call_as(presence, act, quote: nil, digest: nil)
      body = { code: @plan.code, seal: (@plan.digest if act == "apply"), digest:, quote: }.compact
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/focus/#{act}.json", params: body.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end

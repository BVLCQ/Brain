require "test_helper"

# How what went to his calendar, and what Auto-sync took out of it, reads on Foco's register (P6-08b, Doors::Register): by what Brain found after, and
# never by what the agent that writes or deletes says of itself (spec/06 §3). The agent and the calendar are fake.
class DoorRegisterCalendarTest < ActionDispatch::IntegrationTest
  include MachineZone, FakeCalendar, QueryCounting

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/foco" }.freeze

  setup do
    travel_to Current.zone.parse("2026-12-14 12:00")
    open_the_calendar
    Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
    @plan = acting_as(:owner) { Focus::Plan.make }
  end

  test "a plan put there reads as the send ended, and one in several turns has one ending" do
    apply
    assert_register %w[ done looked ], "O seu agente diz que a agenda está como você aprovou."

    events.clear
    one_at_a_time("calendar_events") { apply }
    assert_register %w[ done part part looked ], "O seu agente diz que a agenda está como você aprovou.", of: 4
  end

  test "a plan that did not go whole is not said as done: cut halfway, in doubt, and a count that does not match" do
    stops_after(1)
    apply
    assert_register %w[ looked unconfirmed looked ], "Gravados: 1 de 3"

    events.clear
    calendar = @harness_machine.answer
    @harness_machine.answer = ->(call) { self.mute = turns.size >= 4; calendar.call(call) }
    apply
    assert_equal "falhou", Run.last.status
    assert_register %w[ unseen unconfirmed looked ], Run.last.steps.sole.message, of: 3

    self.mute = nil
    @harness_machine.answer = calendar
    events.clear
    self.bends = ->(answer) { turns.last[:allowed].include?("create_event") ? answer.merge(marked: 40) : answer }
    apply
    assert_register %w[ warned looked ], "contou na agenda 40", of: 2
    assert_select "[data-door-run=done]", count: 0
  end

  test "what Auto-sync took out is said by the look after: out, still there, and not known until a later round looks" do
    apply
    close @plan.blocks
    before = events.deep_dup
    on_the_delete { |answer| answer.tap { events.replace(before) } }
    ended { round }
    assert_register %w[ looked unknown looked ], "Ainda não se sabe se 3 blocos saíram da agenda.", of: 3

    self.bends = nil
    calendar, asked = @harness_machine.answer, turns.size
    @harness_machine.answer = ->(call) { self.mute = turns.size >= asked + 2; calendar.call(call) }
    ended { round }
    assert_equal %w[ unseen unknown looked looked failed looked ], states.first(6), "the look of this round settled what the one before said"
    assert_select "[data-door-run=failed]", text: /Um olhar depois mostrou que 3 blocos ainda estão na agenda\./

    self.mute = nil
    @harness_machine.answer = calendar
    ended { round }
    assert_equal %w[ looked unseen done looked ], states.first(4)
    assert_select "[data-door-run=done]", text: /Um olhar depois mostrou que 3 blocos não estão mais na agenda\./
    assert_select "[data-door-run=failed]", count: 1
    assert_select "[data-door-run=done]", text: /feito pelo Auto-sync, sem ninguém presente .* sem aprovação a cada vez: a porta declara que faz isto sozinha/m
    assert_select "[data-door-run] a", text: "Abrir a página", minimum: 1
  end

  test "each turn of a round that takes out says what became of its own blocks" do
    apply
    close @plan.blocks
    stays = events.first.then { |id, event| { id => event } }
    self.bends = ->(answer) { answer.tap { events.merge!(stays) if turns.last[:allowed].include?("delete_event") } }
    one_at_a_time("calendar_removal") { 2.times { ended { round } } }

    said = css_select_register.filter_map { |line| line.css("[data-door-ending]").text.squish.presence if line["data-door-run"].in?(%w[ done failed ]) }
    assert_equal [ "1 bloco ainda está na agenda", "1 bloco não está mais na agenda", "1 bloco não está mais na agenda" ], said.first(3).map { it[/1 bloco [^.]+/] }.sort
  end

  test "one the agent never answered says what a look found since, or that nobody knows, and never what a later round was asked for" do
    apply
    close @plan.blocks
    calendar, asked = @harness_machine.answer, turns.size
    @harness_machine.answer = ->(call) { turns.size > asked ? raise(Interrupt) : calendar.call(call) }
    assert_raises(Interrupt) { round }
    assert_register %w[ unknown looked ], "Ainda não se sabe se 3 blocos saíram da agenda.", of: 2
    assert_select "[data-door-run=unknown]", text: /O agente não respondeu\./

    @harness_machine.answer = calendar
    ended { round }
    assert_equal %w[ looked done looked failed looked ], states.first(5)
    assert_select "[data-door-run=failed]", text: /O agente não respondeu\..*3 blocos ainda estão na agenda/m
  end

  test "a removal whose round is not here any more says that nothing tells" do
    apply
    close @plan.blocks
    ended { round }
    Run.where(kind: "auto_sync").update_all(kind: "de_outra_versao")
    open_register
    assert_select "[data-door-run=unknown]", text: /O agente disse que fez\. Nada aqui diz se o Brain conferiu depois\./
  end

  test "asks as many queries for many rounds as for one" do
    apply
    close @plan.blocks
    before = events.deep_dup
    on_the_delete { |answer| answer.tap { events.replace(before) } }
    ended { round }
    open_register
    few = queries_in { open_register }
    3.times { ended { round } }
    assert_equal few, queries_in { open_register }
  end

  private
    def apply
      get dev_session_path
      asked = { code: @plan.code, seal: @plan.digest }
      post "/focus/apply", params: asked, headers: PAGE
      post "/focus/apply", params: asked.merge(gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind: "calendar_send").last.execute_now
    end

    def close(blocks) = Task.where(code: blocks.map(&:task)).update_all(status: "fechada")

    # The step's own words are Run's to keep; here only the register is read.
    def ended
      yield
    rescue Run::Warning, Run::Failure, Run::Skipped => told
      told.message
    end

    def on_the_delete(&) = self.bends = ->(answer) { turns.last[:allowed].include?("delete_event") ? yield(answer) : answer }

    def one_at_a_time(of)
      fits = Doors::AgentRun.method(:fits?)
      Doors::AgentRun.define_singleton_method(:fits?) { |payload, kind: payload["kind"]| kind == of ? payload.values_at("create", "delete").sum(&:size) <= 1 : fits.call(payload, kind:) }
      yield
    ensure
      Doors::AgentRun.define_singleton_method(:fits?, fits)
    end

    def open_register
      get dev_session_path
      get settings_doors_path(porta: "focus")
      assert_response(:success) || true
    end

    def css_select_register = open_register && css_select("[data-door-run]")
    def states = css_select_register.map { it["data-door-run"] }

    # The states of the newest lines, and the words of the one ending they have between them.
    def assert_register(expected, words, of: nil)
      assert_equal expected, of ? states.first(of) : states
      endings = css_select("[data-door-run]").first(expected.size).flat_map { it.css("[data-door-ending]").map { |ending| ending.text.squish } }
      assert_equal 1, endings.size, endings.inspect
      assert_includes endings.sole, words
    end
end

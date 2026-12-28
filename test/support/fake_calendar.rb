# Google Calendar and an agent that does with it exactly what the prompts of Doors::Calendar ask (P6-02c): no connector is ever
# called. `events` is what is there ({ id => { "title", "start", "end", "description" } }, and any of Doors::Calendar::MORE that somebody
# set). It answers the fields the prompt names, and before it deletes it compares what the prompt says to compare: a prompt that
# forgets one of them is a test that fails. It looks at the hour then too, when the prompt says to. `dies` stops the agent `:before` it does
# anything, or after so many writes (a creation or a deletion); `mute` answers what Brain cannot read, once the work is done; `bends`
# changes its answer. `turns` are what each run was handed, with the operations it was allowed.
module FakeCalendar
  include ConnectedAgent

  # What each of Doors::Calendar::MORE is called where the prompt says when an event may be deleted.
  COMPARED = { "visibility" => "particular", "availability" => "ocupado", "location" => "local", "attendees" => "convidados", "recurrence" => "repetição",
    "meeting" => "chamada de vídeo", "color" => "cor", "reminders" => "lembretes", "attachments" => "anexos" }.freeze

  attr_accessor :dies, :mute, :bends

  def events = @events ||= {}
  def turns = @turns ||= []

  # Foco on, its door his, and Claude Code connected and answering for the fake calendar.
  def open_the_calendar
    @harness_machine.install_program("claude-code")
    connect_agent
    acting_as(:owner) do
      Extension.turn_on("focus", consent: %w[ focus ]) unless Brain::Extensions.on?("focus")
      calendar_door.turn_on
    end
    @harness_machine.answer = ->(call) { answer_for(call) }
  end

  def calendar_door = DoorSetting.of([ "focus" ]).first

  # An event of Brain's as a payload has it.
  def event(title, from, to, code: "FOCUS-0901", id: nil)
    from, to = [ from, to ].map { Current.zone.parse(it) }
    { "id" => id, "title" => title, "start" => from.iso8601, "end" => to.iso8601, "description" => "TASK-0901\n#{Doors::Calendar.mark(code, title:, from:, to:)}" }.compact
  end

  # Puts it there by hand, and answers its id.
  def put(event, id: "ev#{@put = @put.to_i + 1}demo")
    events[id] = event.except("id")
    id
  end

  # The next agent that writes stops after so many writes and says nothing Brain can read.
  def stops_after(writes)
    @harness_machine.answer = lambda do |call|
      next answer_for(call) unless allowed_in(call).intersect?(%w[ create_event delete_event ])

      begin
        self.dies = writes
        answer_for(call)
      rescue Interrupt
        FakeHarnessMachine::Result.new(ok: false, out: "", code: nil, timed_out: true)
      ensure
        self.dies = nil
        @harness_machine.answer = ->(later) { answer_for(later) }
      end
    end
  end

  # Auto-sync's step of Foco, as a round runs it: with the run in the journal, at work, and its lock held. Answers its words.
  def round
    run = Run.create!(kind: "auto_sync", status: "rodando", presence: "owner", actor_kind: "owner")
    run.steps.create!(key: "focus", label: "Foco", position: 0, state: "rodando")
    Run::Lock.hold(run) { acting_as(:system) { AutoSync::Steps.focus(run) } }
  ensure
    run&.update!(status: "concluido")
  end

  private
    def answer_for(call)
      prompt = call.argv[2]
      asked = JSON.parse(prompt[/^\{.*\z/m])
      @answered = [ "id", *prompt[/Cada evento tem todos.*?\. /m].to_s.scan(/"(\w+)"/).flatten ].uniq
      @compared = prompt[/Só o apague.*?\. /m].to_s.then { |rule| COMPARED.filter_map { |field, word| field if rule.include?(word) } }
      @counted = prompt.include?('"marked": o número')
      @spares_begun = prompt.include?("se o evento já tiver começado, não mexa nele")
      allowed = allowed_in(call)
      turns << { asked:, allowed: }
      raise Interrupt if dies == :before

      document = asked.key?("ids") ? look_at(asked) : act_on(asked, allowed)
      document[:marked] = marked(asked).size if @counted
      document = bends.call(document) if bends
      out = mute ? "Pronto!" : JSON.generate(document)
      FakeHarnessMachine::Result.new(ok: true, out: JSON.generate({ type: "result", subtype: "success", session_id: SecureRandom.uuid, is_error: false, permission_denials: [], result: out }), code: 0, timed_out: false)
    end

    def allowed_in(call) = call.argv[call.argv.index("--allowedTools") + 1..].take_while { !it.start_with?("--") }.map { it.split("__").last }

    def look_at(asked)
      { status: "ok", events: (marked(asked) | (asked["ids"] & events.keys)).map { read(it) }, gone: asked["ids"] - events.keys }
    end

    # The ids of the events with a line of Brain's in the days it was given, as list_events finds them.
    def marked(asked)
      raise "list_events is not allowed" unless turns.last[:allowed].include?("list_events")

      from, to = asked.values_at("from", "to").map { Time.iso8601(it) }
      events.select { |_, it| it["description"].to_s.match?(/^brain:/) && Time.zone.parse(it["start"]) < to && Time.zone.parse(it["end"]) > from }.keys
    end

    def act_on(asked, allowed)
      done, seen, gone = 0, [], []
      asked["create"].to_a.each do |event|
        raise Interrupt if dies == done
        raise "create_event is not allowed" unless allowed.include?("create_event")

        seen << put(event)
        done += 1
      end
      asked["delete"].each do |event|
        raise Interrupt if dies == done
        raise "delete_event is not allowed" unless allowed.include?("delete_event")

        if events[event["id"]].nil? || (as_asked?(events[event["id"]], event) && !(@spares_begun && Time.iso8601(event["start"]) <= Current.time))
          events.delete(event["id"])
          gone << event["id"]
          done += 1
        else
          seen << event["id"]
        end
      end
      { status: "ok", events: seen.map { read(it) }, gone: }
    end

    def as_asked?(there, event)
      there.slice(*Doors::Calendar::FIELDS) == event.except("id") && @compared.all? { !there.key?(it) || Doors::Calendar::MORE.fetch(it).(there[it]) }
    end

    # As get_event answers it: what nobody set is null, but for what Brain asked of a new event.
    def read(id)
      event = { "id" => id, "visibility" => "private", **events.fetch(id) }
      @answered.index_with { event[it] }
    end
end

# The same, apart from the test, for one that has other `events` (CatalogSamples).
class CalendarApart < SimpleDelegator
  include FakeCalendar

  def initialize(test, machine)
    super(test)
    @harness_machine = machine
  end

  def acting_as(_who) = yield
end

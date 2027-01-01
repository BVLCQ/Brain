# How the memory is, in one word for every page that says it (the sidebar's foot, Visão geral, the conversation's panel, Saúde): by his
# settings, and by what the watch saw last (Services::Watch). It asks nobody, so a page never waits for a server that is away, and it
# calls nothing well that nobody saw: with no look, an old one, or one made while the memory was off, it is `unchecked`.
class Memory::Condition
  # The watch looks every five minutes, and not while a memory job is at work. Past three looks missed, what it saw is no longer of now.
  FRESH = 15.minutes

  # What the watch calls a server with no answer to give, and one that is not there (Memory::Runtime#diagnose). Any other trouble it
  # names asks for his look, but for the decider's, which is not the memory's.
  DOWN = %w[ runtime_stopped server_stopped server_unhealthy ].freeze
  MISSING = %w[ runtime_missing server_missing ].freeze

  LEVELS = { on: :success, off: :neutral, unchecked: :neutral }.freeze

  # Writes what a look found, and tells the open pages when it is another thing than before: a note is a file, which no event announces.
  def self.note(watch, state:)
    before = new(note: state.watch).seen
    state.update(watch:)
    return if new(note: watch).seen == before

    Health::Report.forget
    AfterCommit.contain("the live update of the memory's condition") { Event.broadcast_refresh }
  end

  def initialize(note: nil)
    @note = note
  end

  def state
    @state ||=
      if Memory.mode == "none" then :off
      elsif Memory.provider.nil? then :unprovided
      elsif Memory::Provider.broken?(Memory.provider, report: false) then :broken
      elsif MemorySetup.current.unsupported then :unsupported
      else trouble || (looked? ? :on : :unchecked)
      end
  end

  # `success`, `warning` or `neutral`.
  def level = LEVELS.fetch(state, :warning)

  # The section of Configurações where what the watch saw, or did not see, is put right; nil when the state is not of its look.
  def leads
    (Memory.elsewhere? ? "memory" : "health") if state.in?(%i[ down missing trouble unchecked ])
  end

  # With no memory to speak of: turned off, or no extension that gives it.
  def off? = state.in?(%i[ off unprovided ])

  # What the watch named on this computer, a key of `memory.runtime.problems`, or nil. One left from while the memory was off is not of now.
  def problem = (note["problem"].presence unless note["off"])

  def looked? = !note["off"] && !!checked_at&.after?(FRESH.ago)

  def seen = [ state, problem, note["other"], note["decider"] ]

  # A file that cannot be read says nothing of the memory, and takes no page down.
  def note
    @note ||= Memory::Runtime::State.new(Memory::Runtime.machine.data_dir).watch
  rescue SystemCallError => error
    Rails.error.report(error, handled: true)
    @note = {}
  end

  private
    def trouble
      if Memory.elsewhere? then away(Memory::OtherServer::Standing.new(note:).problem)
      elsif problem.in?(DOWN) then :down
      elsif problem.in?(MISSING) then :missing
      elsif problem && !problem.start_with?("decider") then :trouble
      end
    end

    def away(answer)
      answer == "unanswered" ? :down : (:trouble if answer)
    end

    def checked_at
      Time.zone.parse(note["checked_at"].to_s)
    rescue ArgumentError
      nil
    end
end

# This Brain's memory in the switch from Brain 2 (H-02, P9-03d, ADR-0036 items 26 to 30). It is made from the records here alone, by the
# memory's own sync (Memory::Sync), whatever extension provides it: the import has asked for that already, so the switch only asks for what
# is still missing, and never clears nor sends again what the memory has. Of Brain 2's memory nothing is read, stopped or touched.
#
# Nothing that costs begins here. The LLM reads by a yes of its own, with the cost before it, on Memória (Memory::Agreement), and the
# switch says when that one is missing. All of it is told by Brain's own records and by what the watch saw last: no server is asked.
#
# The extension that gives the memory may be anybody's, and broken. No question here raises for it: the memory is `unseen` then, and the
# switch, its way back and the page go on.
class Brain2::Switch::Remembering
  # Those in which the switch has nothing to ask of the memory, and those that wait for him.
  OFF, HIS = %i[ off unprovided ].freeze, %i[ waits untold unseen ].freeze

  # `waits`: the LLM of the full mode has no yes for what is here. `read`: it has. `untold`: nobody knows what the server has. `unseen`: it
  # could not be looked at.
  def state = seen[:state]

  # Why the memory takes no document now, in the words of Saúde, or nil.
  def problem = seen[:problem]

  # Whether the LLM reads, and is paid for, what comes in from now on: by the yes that stands, or by that of the job at work.
  def read_on? = seen[:read_on]

  def his? = state.in?(HIS) || problem.present?

  # What the page says once he switched, and nil when there is nothing for him to know.
  def standing
    [ (I18n.t(state, scope: "brain2_switch.memory.page") if state.in?([ *OFF, *HIS, :rebuilding ])), (I18n.t("brain2_switch.memory.held", problem:) if problem) ].compact.join(" ").presence
  end

  # The switch's step. It neither waits for the memory nor fails for it: the records are here, whatever becomes of what is made from them.
  def ask
    told = say_what_is_asked
  rescue StandardError, ScriptError => error
    Rails.error.report(error, handled: true)
    raise Run::Warning, I18n.t("brain2_switch.memory.unseen")
  else
    raise Run::Skipped, told if state.in?(OFF)
    raise Run::Warning, told if his?

    told
  end

  private
    def say_what_is_asked
      return I18n.t("brain2_switch.memory.unseen") if state == :unseen
      return say_step if state.in?(OFF) || state == :rebuilding

      sync = Memory::Sync.new
      Memory::Sync.request_later if sync.report.pending.positive?
      told = if state == :waits then say_step(**sync.preview.then { { documents: documents(it.documents["memory"].to_i), cost: it.cost_label } })
      elsif state == :untold then say_step
      else say_missing(sync.missing) || say_step
      end
      [ told, (I18n.t("brain2_switch.memory.held", problem:) if problem) ].compact.join(" ")
    end

    # What is still to be there, of both banks; the LLM reads the memory's alone. One that only waits to leave is not missing.
    def say_missing(banks)
      return if banks.empty?

      by_llm = banks["memory"].to_i if state == :read
      [ I18n.t("brain2_switch.memory.missing.sent", count: banks.values.sum), (I18n.t("brain2_switch.memory.missing.read", count: by_llm) if by_llm&.positive?) ].compact.join(" ")
    end

    def documents(count) = I18n.t("brain2_switch.memory.documents", count:)

    def seen
      @seen ||= begin
        state = look
        { state:, problem: (what_keeps_it unless state.in?(OFF)), read_on: state == :read || (state == :rebuilding && reading.wanted == Memory::Reading::BY_LLM) }
      rescue StandardError, ScriptError => error
        Rails.error.report(error, handled: true)
        { state: :unseen }
      end
    end

    def look
      if Memory.mode == "none" then :off
      elsif Memory.provider.nil? then :unprovided
      elsif Memory::Provider.broken?(Memory.provider) then :unseen
      elsif Run.at_work(Memory::Runtime::Kinds::REMAKES) then :rebuilding
      elsif Memory.untold? then :untold
      elsif reading.wanted != reading.current then :waits
      else reading.current == Memory::Reading::BY_LLM ? :read : :kept
      end
    end

    def what_keeps_it = MemorySetup.current.unsupported || (Memory::OtherServer::Standing.new.to_s if Memory.elsewhere?) || trouble&.then { I18n.t(it, scope: "memory.runtime.problems", default: nil) }

    # A server set as before his last choice gets nothing (Memory.withheld?), whether the watch has looked since or not.
    def trouble
      watch = Memory::Runtime.new.state.watch
      if Memory.withheld? then "settings_stale"
      elsif !watch["off"] then watch["problem"].presence&.then { it unless it.start_with?("decider") }
      end
    end

    def reading = @reading ||= Memory::Reading.new

    def say_step(**values) = I18n.t(state, scope: "brain2_switch.memory.step", **values)
end

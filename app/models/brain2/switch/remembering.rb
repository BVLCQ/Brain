# This Brain's memory in the switch from Brain 2 (H-02, P9-03d, ADR-0036 items 24 to 28). It is made from the records here alone, by the
# memory's own sync (Memory::Sync), whatever extension provides it: the import has asked for that already, so the switch only asks for what
# is still missing, and never clears nor sends again what the memory has. Of Brain 2's memory nothing is read, stopped or touched.
#
# Nothing that costs begins here. The LLM reads by a yes of its own, with the cost before it, on Memória (Memory::Agreement), and the
# switch says when that one is missing. All of it is told by Brain's own records and by what the watch saw last: no server is asked.
class Brain2::Switch::Remembering
  # Those in which the switch has nothing to ask of the memory, and those that wait for him.
  OFF, HIS = %i[ off unprovided ].freeze, %i[ waits untold ].freeze

  # `waits`: the LLM of the full mode has no yes for what is here. `read`: it has. `untold`: nobody knows what the server has.
  def state
    @state ||= if Memory.mode == "none" then :off
    elsif Memory.provider.nil? then :unprovided
    elsif Run.at_work(Memory::Runtime::Kinds::REMAKES) then :rebuilding
    elsif Memory.untold? then :untold
    elsif reading.wanted != reading.current then :waits
    else reading.current == Memory::Reading::BY_LLM ? :read : :kept
    end
  end

  # Why the memory takes no document now, in the words of Saúde, or nil.
  def problem
    return if state.in?(OFF)

    MemorySetup.current.unsupported || seen&.then { I18n.t(it, scope: "memory.runtime.problems", default: nil) }
  end

  def his? = state.in?(HIS) || problem.present?

  # What the page says once he switched, and nil when there is nothing for him to know.
  def standing
    [ (I18n.t(state, scope: "brain2_switch.memory.page") if state.in?([ *OFF, *HIS, :rebuilding ])), (I18n.t("brain2_switch.memory.held", problem:) if problem) ].compact.join(" ").presence
  end

  # The switch's step. It neither waits for the memory nor fails for it: the records are here, whatever becomes of what is made from them.
  def ask
    told = say_what_is_asked
  rescue StandardError => error
    Rails.error.report(error, handled: true)
    raise Run::Warning, I18n.t("brain2_switch.memory.unseen")
  else
    raise Run::Skipped, told if state.in?(OFF)
    raise Run::Warning, told if his?

    told
  end

  private
    def say_what_is_asked
      return say_step if state.in?(OFF) || state == :rebuilding

      sync = Memory::Sync.new
      missing = sync.report.pending
      Memory::Sync.request_later if missing.positive?
      told = if state == :waits then say_step(**sync.preview.then { { documents: documents(it.documents["memory"].to_i), cost: it.cost_label } })
      elsif state == :untold then say_step
      else missing.positive? ? I18n.t(state, scope: "brain2_switch.memory.missing", count: missing) : say_step
      end
      [ told, (I18n.t("brain2_switch.memory.held", problem:) if problem) ].compact.join(" ")
    end

    def documents(count) = I18n.t("brain2_switch.memory.documents", count:)

    # A server set as before his last choice gets nothing (Memory.withheld?), whether the watch has looked since or not.
    def seen
      watch = Memory::Runtime.new.state.watch
      if Memory.withheld? then "settings_stale"
      elsif !watch["off"] then watch["problem"].presence&.then { it unless it.start_with?("decider") }
      end
    end

    def reading = @reading ||= Memory::Reading.new

    def say_step(**values) = I18n.t(state, scope: "brain2_switch.memory.step", **values)
end

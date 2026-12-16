# The decider (P5-08, G-08, H-07, N-11), as the Core asks it: whether one is on, and whether two tasks are the same.
# (Decider, at the top level, is a person who made a Decision.)
#
# One is on when memory runs (`embed` or `full`), the owner chose a hosted decider and typed his consent to it
# (spec/05 §3), and the memory provider that is on can decide (MemoryProvider::DECIDE_CAPABILITY). The local decider
# is not on anywhere until its installer comes (part 2 of P5-08). The question carries only the two tasks' codes,
# titles and people's slugs, and the decider Slot, which holds no key: the Core puts the key in on the way out
# (Brain::Extensions.request). A decider that is off, down, refused by Outbound, missing its key or answering no yes or
# no raises Unavailable, worded in PT-BR, and the caller proposes instead (Task::Duplicable#merge_or_propose).
class Memory::Decider
  class Unavailable < StandardError; end

  MemoryProvider = Brain::Extensions::MemoryProvider

  # How a call fails on the way: the connection refused or reset, a timeout, a closed socket.
  NETWORK_ERRORS = [ Timeout::Error, SystemCallError, SocketError, IOError ].freeze

  def initialize(setup: MemorySetup.current, provider: Memory.provider)
    @setup = setup
    @provider = provider
  end

  def available?
    hosted? && deciding_provider.present?
  end

  # The decider's Verdict on whether `task` is a duplicate of `other`.
  def same_task?(task, other)
    raise Unavailable, I18n.t("memory.decider.none") unless available?

    deciding_provider.decide(question(task, other)).tap do |verdict|
      raise Unavailable, I18n.t("memory.decider.malformed") unless verdict.is_a?(MemoryProvider::Verdict)
    end
  rescue MemoryProvider::Unavailable, Brain::Extensions::Refused, Outbound::Refused, *NETWORK_ERRORS => error
    raise Unavailable, I18n.t("memory.decider.unavailable", reason: error.message)
  end

  private
    def hosted?
      @setup.runs?("decider") && @setup.leaves_machine?("decider") && @setup.consents["decider"].present?
    end

    # The provider's class, when its extension's manifest says it decides and it answers `decide`.
    def deciding_provider
      if @provider && Brain::Extensions.registry.manifest(@provider.extension)&.capabilities&.include?(MemoryProvider::DECIDE_CAPABILITY)
        provider = @provider.attributes.fetch(:provider).constantize
        provider if provider.respond_to?(:decide)
      end
    end

    def question(task, other)
      MemoryProvider::Question.new(kind: "same_task", subjects: [ task, other ].map { subject_of(it) },
        slot: @setup.snapshot.slots.fetch("decider"))
    end

    def subject_of(task)
      profile = task.similarity_profile
      MemoryProvider::Subject.new(code: profile.code, title: profile.title, people: profile.people)
    end
end

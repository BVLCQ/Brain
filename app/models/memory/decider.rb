# The decider (P5-08, G-08, H-07, N-11), as the Core asks it: whether one is on, and whether two tasks are the same.
# (Decider, at the top level, is a person who made a Decision.)
#
# One is on when memory runs (`embed` or `full`), the memory provider that is on can decide
# (MemoryProvider::DECIDE_CAPABILITY), and the owner chose either a hosted decider and typed his consent to it
# (spec/05 §3), or the local one, on a Mac with Apple Silicon, installed by its live job (Memory::Runtime::Mlx, part 2
# of P5-08), whose address the Core puts in the Slot. The question carries only the two tasks' codes,
# titles and people's slugs, and the decider Slot, which holds no key: the Core puts the key in on the way out
# (Brain::Extensions.request). A decider that is off, down, refused by Outbound, missing its key or answering no yes or
# no raises Unavailable, worded in PT-BR, and the caller proposes instead (Task::Duplicable#merge_or_propose).
class Memory::Decider
  class Unavailable < StandardError; end

  MemoryProvider = Brain::Extensions::MemoryProvider

  # How a call fails on the way: the connection refused or reset, a timeout, a closed socket.
  NETWORK_ERRORS = [ Timeout::Error, SystemCallError, SocketError, IOError ].freeze

  # The two demo tasks the runtime's verify step asks about (Memory::Runtime::Kinds), by their titles' keys in
  # memory.decider.check: one real judgement, with nothing of the owner's in it.
  CHECK_SUBJECTS = { "TASK-0001" => "first", "TASK-0002" => "second" }.freeze

  def initialize(setup: MemorySetup.current, provider: Memory.provider, runtime: nil)
    @setup = setup
    @provider = provider
    @runtime = runtime
  end

  def available?
    (hosted? || local?) && deciding_provider.present?
  end

  # The decider's Verdict on whether `task` is a duplicate of `other`.
  def same_task?(task, other)
    ask(*[ task, other ].map { subject_of(it) })
  end

  # The local decider's verify step: one judgement on two demo tasks, any yes or no passing. Raises Run::Failure with
  # the reason, in PT-BR, for the live job's card.
  def check
    ask(*CHECK_SUBJECTS.map { |code, key| MemoryProvider::Subject.new(code:, title: I18n.t(key, scope: "memory.decider.check"), people: []) })
  rescue Unavailable => error
    raise Run::Failure, error.message
  end

  private
    def ask(*subjects)
      raise Unavailable, I18n.t("memory.decider.none") unless available?

      deciding_provider.decide(question(subjects)).tap do |verdict|
        raise Unavailable, I18n.t("memory.decider.malformed") unless verdict.is_a?(MemoryProvider::Verdict)
      end
    rescue MemoryProvider::Unavailable, Brain::Extensions::Refused, Outbound::Refused, Run::Failure, *NETWORK_ERRORS => error
      raise Unavailable, I18n.t("memory.decider.unavailable", reason: error.message)
    end

    def hosted?
      @setup.runs?("decider") && @setup.leaves_machine?("decider") && @setup.consents["decider"].present?
    end

    # The local decider counts once it is installed: one that is down answers Unavailable, and the caller proposes.
    def local?
      runtime.local_decider? && runtime.decider.installed?
    end

    def runtime
      @runtime ||= Memory::Runtime.new(setup: @setup)
    end

    # The provider's class, when its extension's manifest says it decides and it answers `decide`.
    def deciding_provider
      if @provider && Brain::Extensions.registry.manifest(@provider.extension)&.capabilities&.include?(MemoryProvider::DECIDE_CAPABILITY)
        provider = @provider.attributes.fetch(:provider).constantize
        provider if provider.respond_to?(:decide)
      end
    end

    # The local decider's address is the runtime's port, which the extension cannot read: the Core puts it in the Slot.
    def question(subjects)
      slot = @setup.snapshot.slots.fetch("decider")
      slot = slot.with(base_url: runtime.decider.url) if slot.provider == "local"
      MemoryProvider::Question.new(kind: "same_task", subjects:, slot:)
    end

    def subject_of(task)
      profile = task.similarity_profile
      MemoryProvider::Subject.new(code: profile.code, title: profile.title, people: profile.people)
    end
end

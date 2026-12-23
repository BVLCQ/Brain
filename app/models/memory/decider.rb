# The decider (P5-08, G-08, H-07, N-11), as the Core asks it: whether one is on, and whether two tasks are the same.
# (Decider, at the top level, is a person who made a Decision.)
#
# One is on when memory runs (`embed` or `full`), the memory provider that is on can decide
# (MemoryProvider::DECIDE_CAPABILITY), and the owner chose either a hosted decider and typed his consent to it
# (spec/05 §3), or the local one, on a Mac with Apple Silicon, installed by its live job (Memory::Runtime::Mlx, part 2
# of P5-08), whose address the Core puts in the Slot. The question carries only the two tasks' codes,
# titles and people's slugs, and the decider Slot, which holds no key: the Core puts the key in on the way out
# (Brain::Extensions.request). A decider that is off, down, refused by Outbound, missing its key or answering no yes or
# no raises Unavailable, worded in PT-BR, and the caller proposes instead (Task::Duplicable#merge_or_propose). So does a
# title that cannot be put in the question whole, before anything is asked.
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
    # The decider's verdict, one call recorded (P5-09b): the row is bookkeeping of the call itself, like the
    # egress register's, and records it whether the merge that followed committed or rolled back — the call
    # was made either way. A refused call never left the machine and is not a call; a call that came back
    # without a verdict is recorded as a call only. The decision's events keep the verdict's word; the tokens
    # live only here.
    def ask(*subjects)
      raise Unavailable, I18n.t("memory.decider.none") unless available?

      provider_class = deciding_provider
      asked = question(subjects)
      verdict =
        begin
          provider_class.decide(asked).tap do |answer|
            raise Unavailable, I18n.t("memory.decider.malformed") unless answer.is_a?(MemoryProvider::Verdict)
          end
        rescue Brain::Extensions::Refused, Outbound::Refused => error
          raise Unavailable, I18n.t("memory.decider.unavailable", reason: error.message)
        rescue MemoryProvider::Unavailable, Run::Failure, *NETWORK_ERRORS => error
          Memory::Usage.record_decider_failure(model: slot_model, price: price_of(provider_class, slot_model), at: Current.time)
          raise Unavailable, I18n.t("memory.decider.unavailable", reason: error.message)
        end

      Memory::Usage.record_decider_call(verdict, price: price_of(provider_class, verdict.model), at: Current.time)
      verdict
    end

    # The model the slot would have answered with, for the row of a call that came back without one.
    def slot_model
      @setup.snapshot.slots.fetch("decider").model
    end

    # The price the row records (P5-09b): a slot that runs on this machine costs nothing whatever it
    # recorded; otherwise the provider's measured catalog, or none — never a guess, so the line stays
    # "custo não estimado" when no price is known.
    def price_of(provider_class, model)
      slot = @setup.snapshot.slots.fetch("decider")
      return MemoryProvider::Price.local if slot.local && slot.model == model

      provider_class.respond_to?(:price) ? provider_class.price(model) : nil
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

    # The title is an agent's to write, and the decider's yes lets an agent merge alone. So it goes in on one line, adding
    # none of its own to the question, and only whole: a decider that saw "Comprar" for "Comprar <farinha>" and for
    # "Comprar <sal>" would call them one task. A title that cannot be shown whole is the owner's to judge.
    def subject_of(task)
      profile = task.similarity_profile
      title = AgentText::Cleaning.whole(profile.title) or raise Unavailable, I18n.t("memory.decider.title_not_whole", code: profile.code)

      MemoryProvider::Subject.new(code: profile.code, title:, people: profile.people)
    end
end

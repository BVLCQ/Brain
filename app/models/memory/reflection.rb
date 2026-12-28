# Reflect (spec/05 §6, Brain 2's `memory reflect`): a question answered by the memory server's LLM from what the memory
# bank holds, rather than the excerpts recall cites. It runs in full mode only, as in Brain 2, on a provider that
# reflects (Memory.reflecting_provider); in any other mode it is refused before anything is sent.
#
# The answer is the LLM's synthesis, not a fact: it carries the `[memória]` label and the rule that comes with it (Brain
# 2's R9.4), confirm in the document before stating it. An empty answer is "Não consta"; a server that does not answer,
# or answers outside the contract, is reported and the answer says so. It writes nothing in Brain; the call to the
# server is listed in the egress register, as every call is.
class Memory::Reflection
  LABEL = "[memória]"

  # The longest answer kept, in characters: a page of synthesis, not a document.
  TEXT_MAX = 8_000

  STATES = %w[ answered empty unavailable held another untold ].freeze

  attr_reader :question, :text, :state

  def initialize(question, registry: Brain::Extensions.registry)
    @question = question.to_s
    raise Brain::Error::Validation.new(I18n.t("memory.reflection.question_blank"), field: "question") if @question.strip.empty?

    @text, @state = answer(Memory.reflecting_provider(registry:))
  end

  def none?
    state != "answered"
  end

  def as_json(*)
    { "question" => question, "label" => LABEL, "text" => text, "state" => state, "none" => none?,
      "note" => I18n.t(none? ? "memory.reflection.#{state}" : "memory.reflection.note") }
  end

  private
    # A question of his is not handed to a server that would send it to a provider he does not choose now.
    def answer(provider)
      return [ nil, Memory.silence ] if Memory.silence

      reflection = provider.reflect(question)

      if !reflection.is_a?(Brain::Extensions::MemoryProvider::Reflection)
        raise Brain::Extensions::MemoryProvider::Unavailable, "#{provider} answered a #{reflection.class} to reflect"
      elsif (text = reflection.text.strip).empty?
        [ nil, "empty" ]
      else
        [ text.truncate(TEXT_MAX), "answered" ]
      end
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { reflect: true })
      [ nil, "unavailable" ]
    end
end

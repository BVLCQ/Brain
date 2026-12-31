# What the LLM costs to read documents in full mode (P5-13, H-01, spec/05 §2), estimated before he says yes: the extraction of the facts
# and the consolidation of what they add up to, each at the measured price of its own model. A server cuts a document in chunks, and what
# a chunk costs is mostly not its text: the instructions go with each one, and the answer is priced apart.
#
# The numbers per chunk are Brain 2's, from its own plan for this same work (guides/plans/state-of-memory.md §5.2): 2,500 tokens of
# instructions and 1,600 of answer to extract; about 8 facts, consolidated 20 at a time in calls of 6,000 and 2,000 tokens. They are
# premises, not a measure: the month's real figure is the meter's (Memory::CostMeter). The pages of the mental models and the vectors of
# a cloud provider are not in it, and the words beside it say so.
class Memory::ReadingCost
  CHUNK = 3_000
  EXTRACTION = { input: 2_500, output: 1_600 }.freeze
  CONSOLIDATION = { input: 2_400, output: 800 }.freeze
  # A page of a mental model, written once, from the same premises.
  PAGE = { input: 30_000, output: 3_000 }.freeze

  def initialize(setup: MemorySetup.current, provider: Memory::Provider.of(Memory.provider))
    @setup = setup
    @provider = provider
  end

  # In US dollars, or nil when one of the models has no measured price.
  def of(contents)
    chunks = contents.sum { [ it.size.fdiv(CHUNK).ceil, 1 ].max }
    text = contents.sum { self.class.tokens_of(it) }

    total cost("retain", input: text + chunks * EXTRACTION[:input], output: chunks * EXTRACTION[:output]),
      cost("consolidation", input: chunks * CONSOLIDATION[:input], output: chunks * CONSOLIDATION[:output])
  end

  def of_pages(count) = total(cost("mental_models", input: count * PAGE[:input], output: count * PAGE[:output]))

  # Roughly four characters a token, as providers count Portuguese and English prose.
  def self.tokens_of(text) = (text.size / 4.0).ceil

  private
    def cost(operation, input:, output:)
      if (price = price_of(@setup.models[operation].presence || @setup.model_of("llm"))) && price.input && price.output
        price.cost(input, output, 0)
      end
    end

    # An address of his own on this computer costs nothing, whatever runs there.
    def price_of(model)
      if @setup.vendor("llm") && !@setup.leaves_machine?("llm") then Brain::Extensions::MemoryProvider::Price.local
      elsif @provider.respond_to?(:price) then @provider.price(model)
      end
    rescue Brain::Extensions::MemoryProvider::Unavailable
      nil
    end

    def total(*costs) = (costs.sum if costs.all?)
end

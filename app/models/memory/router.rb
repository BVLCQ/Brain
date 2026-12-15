# Routed recall (spec/05 §4): the provider legs, memory then knowledge, asked of the one memory provider that is on
# (spec/11 §3). With no provider on, or memory set to `none`, the legs are skipped. A leg that fails is reported and
# skipped, so the other still answers; a result that breaks the contract is dropped. The router reads and writes
# nothing else. P5-05 adds the record leg, the ranking, the abstention threshold, the cap and the deadlines to it.
class Memory::Router
  # Brain 2's limit for a recall (spec/05 §5).
  LIMIT = 5

  def initialize(registry: Brain::Extensions.registry)
    @registry = registry
  end

  # The Recollections of each leg in order, each carrying its label and the code it cites.
  def recall(question, limit: LIMIT)
    if (provider = active_provider)
      Brain::Extensions::MemoryProvider::BANKS.flat_map { |bank| leg(provider, question, bank:, limit:) }
    else
      []
    end
  end

  private
    def active_provider
      unless memory_off?
        on = Extension.on.where(name: @registry.memory_providers.map(&:extension)).order(:name).pick(:name)
        @registry.memory_provider_of(on) if on
      end
    end

    # With no setup saved, memory runs in its default mode (embed).
    def memory_off?
      MemorySetup.order(:id).pick(:mode) == "none"
    end

    def leg(provider, question, bank:, limit:)
      Array(provider.attributes[:provider].constantize.recall(question, bank:, limit:))
        .select { it.is_a?(Brain::Extensions::MemoryProvider::Recollection) && it.bank == bank }
        .first(limit)
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { extension: provider.extension, bank: })
      []
    end
end

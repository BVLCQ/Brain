# The memory contract's Core side (spec/05, N-02): the router, the sync that feeds the banks, and the one memory provider
# that is on. Memory is derived data: the database is the truth, and the banks can always be rebuilt from it (H-02).
module Memory
  # With no setup saved, memory runs in its default mode.
  DEFAULT_MODE = "embed"

  # The longest question Brain is asked, in characters: a question, not a document.
  QUESTION_MAX = 2_000

  class << self
    def table_name_prefix
      "memory_"
    end

    def mode
      MemorySetup.order(:id).pick(:mode) || DEFAULT_MODE
    end

    # The registered provider of the one memory extension that is on (spec/11 §3), or nil with none on, or with memory
    # set to `none`.
    def provider(registry: Brain::Extensions.registry)
      unless mode == "none"
        on = Extension.on.where(name: registry.memory_providers.map(&:extension)).order(:name).pick(:name)
        registry.memory_provider_of(on) if on
      end
    end
  end
end

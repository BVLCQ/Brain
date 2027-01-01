# The memory contract's Core side (spec/05, N-02): the router, the sync that feeds the banks, and the one memory provider
# that is on. Memory is derived data: the database is the truth, and the banks can always be rebuilt from it (H-02).
module Memory
  # With no setup saved, memory runs in its default mode, where its vectors can be made (MemorySetup.starting_mode).
  DEFAULT_MODE = "embed"

  # The longest question Brain is asked, in characters: a question, not a document.
  QUESTION_MAX = 2_000

  class << self
    def table_name_prefix
      "memory_"
    end

    def mode
      MemorySetup.order(:id).pick(:mode) || MemorySetup.starting_mode
    end

    # The registered provider of the one memory extension that is on (spec/11 §3), or nil with none on, or with memory
    # set to `none`.
    def provider(registry: Brain::Extensions.registry)
      unless mode == "none"
        on = extension(registry:)
        registry.memory_provider_of(on) if on
      end
    end

    # The memory extension that is on, by name, whatever the mode; nil with none on.
    def extension(registry: Brain::Extensions.registry)
      Extension.on.where(name: registry.memory_providers.map(&:extension)).order(:name).pick(:name)
    end

    # Where memory sends what it sends: the hosts outside this machine, none for a memory that is all here; nil while it is
    # off. A restored Brain asks for no sync that would go further than the one that was there did (Restore::Outcome).
    def reach
      MemorySetup.current.egress.flat_map(&:hosts).uniq if provider
    end

    # Whether the memory is in a server that is not Brain's (MemorySetup::Elsewhere): the one here is left as it is, and nothing asks it.
    def elsewhere? = MemorySetup.current.elsewhere?

    # Whether the server here would send what it gets to a provider he does not choose now (Memory::ServerSetup): no document and no
    # question of his goes to it until it is created again. One Brain does not know is not held: it says so, and Reparar settles it.
    def withheld?
      provider.present? && !elsewhere? && ServerSetup.new.refused.any?
    end

    # Whether the server still has what another Brain handed it (Memory::Document.of_another): nothing is asked of it until the sync has
    # replaced or taken back all of it, so no fact of that Brain answers for a record of this one. Between the first start after a switch
    # and what follows it (Backup::Restore::Outcome) nobody knows yet whose they are, so they may be another's.
    def of_another?
      provider.present? && (Memory::Document.of_another.exists? || Backup::Restore.arrived?(Backup::Restore.job.read))
    end

    # Whether nobody can tell what the server has (Memory::Document.lose_track): it is asked nothing until he rebuilds the memory.
    def untold? = provider.present? && Memory::Document.untold?

    # Why the server is asked nothing now, as an answer's leg says it, or nil.
    def silence
      if withheld? then "held"
      elsif untold? then "untold"
      elsif of_another? then "another"
      end
    end

    # The provider that reflects, for reflect and the mental models (P5-07): they run in full mode only, as
    # in Brain 2, on a provider whose manifest says it reflects. Anything else is refused, in PT-BR, before anything is
    # sent.
    def reflecting_provider(registry: Brain::Extensions.registry)
      if mode != "full"
        raise Brain::Error::Validation.new(I18n.t("memory.reflection.not_full"), field: "mode")
      elsif (provider = reflecting_provider_or_nil(registry:)).nil?
        raise Brain::Error::Validation.new(I18n.t("memory.reflection.unsupported"), field: "mode")
      else
        Memory::Provider.of(provider)
      end
    end

    # Whether reflect is open now: full mode on a provider that reflects, with no call to the server. The /ask panel's
    # Refletir (P5-07b) shows only where it is true.
    def reflecting?(registry: Brain::Extensions.registry)
      mode == "full" && reflecting_provider_or_nil(registry:).present?
    end

    private
      def reflecting_provider_or_nil(registry:)
        provider = provider(registry:)
        provider if provider && registry.manifest(provider.extension)&.capabilities&.include?(Brain::Extensions::MemoryProvider::REFLECT_CAPABILITY)
      end
  end
end

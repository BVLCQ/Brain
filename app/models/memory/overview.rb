# The four tiles of Memória (P5-10a, the owner's pick C of `cfg-memoria`: "Números no topo"), each computed here from
# Brain's own records and, for the two that would wait for the memory server, in the frame that loads them on its own
# (`settings_memory_status_path`). A tile with nothing to show says so in words, never a blank; a state is never
# promised from what Brain only keeps on file: "no ar" is said only when the server answered the health check.
class Memory::Overview
  Mode = Data.define(:mode, :label, :detail)
  Documents = Data.define(:total, :by_bank) do
    def empty? = total.zero?
  end
  Cost = Data.define(:meter)
  Server = Data.define(:value, :note)

  attr_reader :setup, :cost

  def initialize(setup: MemorySetup.current, now: Current.time)
    @setup = setup
    @cost = Memory::CostMeter.new(setup:, now:)
  end

  # The mode with what it means, in the screen's words.
  def mode
    Mode.new(mode: setup.mode, label: I18n.t(setup.mode, scope: "settings.memory.modes"),
      detail: I18n.t(setup.mode, scope: "configurations.memory.mode.descriptions"))
  end

  # What Brain handed the banks and they confirmed (its own record, Memory::Document): per bank, and the total.
  def documents
    by_bank = Memory::Document.where(state: "stored").group(:bank).count
    Documents.new(total: by_bank.values.sum, by_bank: Brain::Extensions::MemoryProvider::BANKS.index_with { by_bank.fetch(it, 0) })
  end

  # The server, as it answers now: memory off and no provider on are words Brain can say without asking; anything else
  # is the provider's health check at the port the runtime picked.
  def server
    if Memory.mode == "none"
      Server.new(value: I18n.t("configurations.memory.server.off"), note: I18n.t("configurations.memory.server.off_note"))
    elsif Memory.provider.nil?
      Server.new(value: I18n.t("configurations.memory.server.unprovided"), note: I18n.t("configurations.memory.server.unprovided_note"))
    else
      begin
        Memory::Runtime.new.check("health")
        Server.new(value: I18n.t("configurations.memory.server.up"), note: I18n.t("configurations.memory.server.up_note"))
      rescue Run::Failure
        Server.new(value: I18n.t("configurations.memory.server.down"), note: I18n.t("configurations.memory.server.down_note"))
      end
    end
  end

  # Whether the machine could be asked right now (the tiles' frame answers this): a memory provider that is on.
  def asks_the_server? = Memory.provider.present?
end

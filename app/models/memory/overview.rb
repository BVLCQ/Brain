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
  Server = Data.define(:state, :value, :note)

  # One bank's line on the Bancos card (P5-10b, spec/05 §7): the documents and the pending Brain's own record holds,
  # when its last sync was, and the facts the server holds — the only number that is not Brain's, asked in the card's
  # frame, never in the page.
  Bank = Data.define(:documents, :pending, :last_sync_at) do
    def empty? = documents.zero? && pending.zero?
  end

  attr_reader :setup

  def initialize(setup: MemorySetup.current, now: Current.time)
    @setup, @now = setup, now
  end

  # Read when it is asked for, since it asks the memory server: a page that shows only the mode and the documents never waits.
  def cost
    @cost ||= Memory::CostMeter.new(setup:, now: @now)
  end

  # The mode with what it means and what leaves with it, in the words of its card.
  def mode
    if setup.elsewhere?
      return Mode.new(mode: setup.mode, label: I18n.t("configurations.memory.elsewhere.mode"), detail: I18n.t("configurations.memory.elsewhere.mode_note"))
    end

    Mode.new(mode: setup.mode, label: I18n.t(setup.mode, scope: "settings.memory.modes"),
      detail: setup.leaving.description)
  end

  # What Brain handed the banks and they confirmed (its own record, Memory::Document): per bank, and the total.
  def documents
    by_bank = Memory::Document.told.where(state: "stored").group(:bank).count
    Documents.new(total: by_bank.values.sum, by_bank: Brain::Extensions::MemoryProvider::BANKS.index_with { by_bank.fetch(it, 0) })
  end

  # The Bancos card's rows (P5-10b): per bank, the documents confirmed and the work not confirmed yet — queued,
  # waiting for a retry or failed — and when the last sync was, all from Memory::Document (its own record, `stored_at`
  # the store's confirmation). The facts are the server's and are asked in the frame, never here.
  def banks
    counts = Memory::Document.told.group(:bank, :state).count
    # What another server waits for (P5-14) is all it does not have, sent or not: the card above says the same number.
    waiting = Memory::Sync.new.missing if setup.elsewhere?
    syncs = Memory::Document.told.where(state: "stored").excluding(Memory::Document.of_another).group(:bank).maximum(:stored_at)

    Brain::Extensions::MemoryProvider::BANKS.index_with do |bank|
      Bank.new(
        documents: counts.fetch([ bank, "stored" ], 0),
        pending: waiting ? waiting.fetch(bank, 0) : counts.fetch([ bank, "queued" ], 0) + counts.fetch([ bank, "failed" ], 0),
        last_sync_at: syncs[bank]
      )
    end
  end

  # The server, as it answers now: memory off and no provider on are words Brain can say without asking; anything else
  # is the provider's health check at the port the runtime picked.
  def server
    case
    when Memory.mode == "none" then Server.new(:off, I18n.t("configurations.memory.server.off"), I18n.t("configurations.memory.server.off_note"))
    when Memory.provider.nil? then Server.new(:unprovided, I18n.t("configurations.memory.server.unprovided"), I18n.t("configurations.memory.server.unprovided_note"))
    when setup.elsewhere? then other_server
    when setup.unsupported then Server.new(:down, I18n.t("configurations.memory.server.down"), I18n.t("configurations.memory.server.unsupported_note"))
    else
      begin
        Memory::Runtime.new.check("health")
        Server.new(:up, I18n.t("configurations.memory.server.up"), I18n.t("configurations.memory.server.up_note"))
      rescue Run::Failure => error
        Server.new(:down, I18n.t("configurations.memory.server.down"),
          error.cause.is_a?(Memory::Provider::Broken) ? error.message : I18n.t("configurations.memory.server.down_note"))
      end
    end
  end

  # What the recall test's card says before the owner asks: memory off; a mode on with no provider to answer; a server that is asked
  # nothing after a switch of Brains, until it is made again (`another`) or he rebuilds it (`untold`); the provider on and the server not
  # answering; or nothing — the legs' own states speak when the answer comes. A class
  # method, so a caller that wants only this word owes no cost-meter read.
  def self.recall_state
    return :off if Memory.mode == "none"
    return :unprovided if Memory.provider.nil?
    return :untold if Memory.untold?
    return :another if Memory.of_another?
    # Another computer's may take its time to say nothing: a page goes by what the watch saw last.
    return Memory::OtherServer::Standing.new.problem ? :down : :on if Memory.elsewhere?

    Memory::Runtime.new.check("health")
    :on
  rescue Run::Failure
    :down
  end

  def recall_state = self.class.recall_state

  # Whether the machine could be asked right now (the tiles' frame answers this): a memory provider that is on.
  def asks_the_server? = Memory.provider.present?

  private
    def other_server
      state = Memory::OtherServer::Standing.new(setup:).problem ? :down : :up
      Server.new(state, I18n.t(state, scope: "configurations.memory.server"), I18n.t("configurations.memory.server.other_note", host: setup.server_host))
    end
end

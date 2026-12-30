# Memória (spec/05 §7, P5-10a): the screen as the owner picked it (`cfg-memoria` C, "Números no topo") — the four
# tiles, the recall test, the Modo and Provedores cards (every apply a live job, Memory::SetupJobs), the egress card
# and the cost card, which loads on its own. The tiles that would wait for the server read in their frame
# (`memory_statuses`); a key's value is never read here: the page says "definida" or "ausente" (M-05).
class Configurations::MemoryController < Configurations::BaseController
  def show
    @setup = MemorySetup.current
    @slots = MemorySetup::Catalog.slots
    @keys_set = Credential.defined_among(@slots.map { MemorySetup.credential_key(it) })
    @overview = Memory::Overview.new
    @broken = Memory::Provider.broken?(Memory.provider)
    @runs = Memory::SetupJobs.visible
  end
end

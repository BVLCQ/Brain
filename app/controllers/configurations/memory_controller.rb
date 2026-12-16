# Memória (spec/05 §3): the mode, each slot's provider and model, whether it leaves the machine, and whether its key
# is set. A key's value is never read here: the page says "definida" or "ausente" (M-05).
class Configurations::MemoryController < Configurations::BaseController
  def show
    @setup = MemorySetup.current
    @slots = MemorySetup::Catalog.slots
    @keys_set = Credential.defined_among(@slots.map { MemorySetup.credential_key(it) })
  end
end

# Memória (spec/05 §7, P5-10a): the screen as the owner picked it (`cfg-memoria` C, "Números no topo") — the four
# tiles, the recall test, the Modo and Provedores cards (every apply a live job, Memory::SetupJobs), the egress card
# and the cost card, which loads on its own. The tiles that would wait for the server read in their frame
# (`memory_statuses`); a key's value is never read here: the page says "definida" or "ausente" (M-05). On top of them all, the two
# places the memory may be in (P5-14, `memoria-servidor` A): `servidor=outro` opens the form under them, and `servidor=voltar` asks
# before going back.
class Configurations::MemoryController < Configurations::BaseController
  def show
    load_page
  end

  private
    def load_page
      @setup = MemorySetup.current
      @slots = MemorySetup::Catalog.slots
      @keys_set = Credential.defined_among([ *@slots, MemorySetup::SERVER ].map { MemorySetup.credential_key(it) })
      @overview = Memory::Overview.new
      @broken = Memory::Provider.broken?(Memory.provider)
      @runs = Memory::SetupJobs.visible
      @standing = Memory::OtherServer::Standing.new(setup: @setup) if @setup.elsewhere?
      @opened = params[:servidor].presence_in(%w[ outro voltar ])
    end
end

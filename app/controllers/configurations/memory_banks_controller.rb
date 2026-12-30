# The Bancos card's body (P5-10b, spec/05 §7), read on its own so the page never waits: the documents, the pending
# and the last sync are Brain's own record (Memory::Overview#banks); the facts are the server's, asked here, one
# line in the egress register as `local`. A server that does not answer says so in words — never a blank, never a
# zero in its place. Only reads, the owner's on both faces.
class Configurations::MemoryBanksController < Configurations::BaseController
  include AsksMemoryProvider

  def show
    @banks = Memory::Overview.new.banks
    @facts = facts_by_bank

    respond_to do |format|
      format.html
      format.json do
        render json: { ok: true, data: { banks: @banks.transform_values { it.to_h }, facts: @facts, reading: Memory::Reading.new.standing },
          summary: t("configurations.memory_banks.show.summary", documents: @banks.values.sum(&:documents)) }
      end
    end
  end

  private
    # The facts each bank holds, from the provider that is on. Nothing on, or a server that does not answer, leaves
    # the bank without a number, and the card says what that means.
    def facts_by_bank
      provider = Memory::Provider.of(Memory.provider)
      return {} if provider.nil?

      Brain::Extensions::MemoryProvider::BANKS.index_with { provider.facts(it) }
    rescue Brain::Extensions::MemoryProvider::Unavailable
      {}
    end
end

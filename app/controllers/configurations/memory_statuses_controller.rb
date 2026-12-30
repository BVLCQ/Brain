# The tiles that would wait for the memory server (P5-10a, pick C of cfg-memoria): the month's cost and the server's
# state, read on their own into the frame between the other two tiles, so the page never waits (as the cost card
# already does). Only reads, the owner's on both faces: the agents have `memory.cost` for the cost, and the server's
# state is no agent's business.
class Configurations::MemoryStatusesController < Configurations::BaseController
  include AsksMemoryProvider

  def show
    @overview = Memory::Overview.new

    respond_to do |format|
      format.html
      format.json do
        render json: { ok: true, data: {
          cost: @overview.cost.as_json,
          documents: { "total" => @overview.documents.total, "by_bank" => @overview.documents.by_bank },
          server: @overview.server.to_h
        }, summary: @overview.server.note }
      end
    end
  end
end

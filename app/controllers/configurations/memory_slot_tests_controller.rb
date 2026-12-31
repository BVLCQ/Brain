# A slot's "Testar" (spec/05 §7): the owner's live job that asks the probe the slot really has — the server's own
# checks for the LLM, the vectors and the reranker, one judgement for the decider (ADR-0027). Started in person, like
# every write of this screen; a slot the mode does not run is refused with the reason, not started, and a second
# memory job waits for the one under way.
class Configurations::MemorySlotTestsController < Configurations::BaseController
  include RefusedOnPage

  command "memory.slot_test", on: :create, kind: :owner_act, ui: true, inverse: "events.undo",
    params: { slot: { type: :string, required: true, enum: MemorySetup::Catalog.slots } },
    example: { slot: "embeddings" }

  def create
    run = Memory::SetupJobs.start_slot_test(params[:slot])
    the_slot = I18n.t(params[:slot], scope: "memory_setup.slots_the")
    summary = t("configurations.memory_slot_tests.create.started", the_slot:)

    respond_to do |format|
      format.html { redirect_to settings_memory_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { slot: params[:slot], run: run.id }, summary: } }
    end
  end
end

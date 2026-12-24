# "Sincronizar agora" (P5-10b, spec/05 §7): the banks' sync on a live card, the run the debounced asks would run.
# Started in person or with the owner's relayed words; an agent alone and an unattended run are refused before the
# run exists. Memory off has nothing to feed: refused in words, where the notice says so. The undo is the job's
# cancel; the sync's rows stay bookkeeping, whatever voice asked.
class Configurations::MemorySyncsController < Configurations::BaseController
  include RefusedOnPage

  command "memory.sync", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", params: {}, example: {}

  def create
    run = Memory::SetupJobs.sync_now
    summary = t("configurations.memory_syncs.create.started")

    respond_to do |format|
      format.html { redirect_to settings_memory_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { run: run.id }, summary: } }
    end
  end
end

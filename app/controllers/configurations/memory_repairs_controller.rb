# The server's Reparar (P5-10b, spec/05 §1 and §7): what the runtime's own diagnose names, repaired on a live card,
# then the verify sequence. A Reparar press never installs (the installer may ask the owner's password): a runtime
# that was never installed is a skip that says so, and points at installing. Started in person or with the owner's
# relayed words; an agent alone and an unattended run are refused before the run exists. The undo is the job's
# cancel; the repairs find their own work done.
class Configurations::MemoryRepairsController < Configurations::BaseController
  include RefusedOnPage

  command "memory.repair", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", params: {}, example: {}

  def create
    run = Memory::SetupJobs.repair
    summary = t("configurations.memory_repairs.create.started")

    respond_to do |format|
      format.html { redirect_to back_to(settings_memory_path), status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { run: run.id }, summary: } }
    end
  end
end

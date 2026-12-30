# The switch of the mental models, on Memória's Modo (P5-13, spec/05 §6, ADR-0022 item 1): off until he turns it on, and only in full
# mode, since each page the server's LLM writes spends his key. It asks nothing of the server: turned on, it opens the sync and the
# refresh (Memory::MentalModels); turned off, or off with full mode, it closes them, and the pages written stay on the server.
class Configurations::MemoryMentalModelsController < Configurations::BaseController
  include RefusedOnPage

  command "memory.mental_models_set", on: :update, kind: :owner_act, ui: true, irreversible: true,
    params: { enabled: { type: :boolean, required: true } }, example: { enabled: true }

  def update
    setup = MemorySetup.current.configure(mental_models: @checked_params["enabled"])
    summary = setup.mental_models ? t("configurations.memory_mental_models.update.on") : t("configurations.memory_mental_models.update.off")

    respond_to do |format|
      format.html { redirect_to settings_memory_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { mental_models: setup.mental_models }, summary: } }
    end
  end
end

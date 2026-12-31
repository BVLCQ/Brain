# A slot's provider (spec/05 §3, §7): the owner's act in the Trocar dialog. Changing the provider — or a custom
# endpoint's host — clears the previous vendor's key (H-06), which the dialog said before applying and nothing brings
# back; a pasted key comes with the change and is written by `MemorySetup#configure` here, in the owner's request,
# never in a run's arguments (it rides `secret`, a filtered parameter, like the key form's). The hosted decider keeps
# the owner's typed consent (spec/05 §3: P-10 does not lift it). Nothing applies to the server while memory is off,
# and what applies when it runs is the live job (Memory::SetupJobs). A refusal (an unknown provider, the full mode
# losing its LLM) answers on the page in the model's words.
class Configurations::MemoryProvidersController < Configurations::BaseController
  include RefusedOnPage, MemoryChange

  command "memory.provider_set", on: :update, kind: :owner_act, ui: true, irreversible: true,
    params: { slot: { type: :string, required: true, enum: MemorySetup::Catalog.slots },
      provider: { type: :string, max: 60 }, secret: { type: :secret, max: 4_000 },
      base_url: { type: :string, max: 2_000 }, model: { type: :string, max: 200 } },
    example: { slot: "llm", provider: "openai", secret: "a chave colada pelo dono" }

  def update
    slot = MemorySetup::Catalog.slots.find { it == params[:slot] } or raise ActiveRecord::RecordNotFound
    choice = params.permit(:provider, :secret, :base_url, :model).to_h.compact_blank
    choice["key"] = choice.delete("secret") if choice["secret"]

    setup = change_memory(slots: { slot => choice })
    provider = setup.provider_of(slot).presence
    summary = t("configurations.memory_providers.update.done", slot: I18n.t(slot, scope: "memory_setup.slots").upcase_first, provider: told_provider(setup, slot), leaving: setup.leaving, job: told_next(setup)).strip

    respond_to do |format|
      format.html { redirect_to back_to(settings_memory_path), status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { slot:, provider:, job: (Memory::SetupJobs.visible.last&.id if @applying) }, summary: } }
    end
  end
end

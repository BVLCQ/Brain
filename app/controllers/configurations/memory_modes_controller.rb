# The mode of memory (spec/05 §3, §7): the owner's act, one press per mode. `full` opens the provider form, and
# choosing a cloud provider is the consent (P-10): there is nothing to type, and `MemorySetup#configure` records the
# consent before it saves anything. A pasted key is a secret, so the write happens here, in the owner's request, and
# what applies to the server afterwards is the live job (Memory::SetupJobs) — none when memory is off, where nothing
# applies. A refusal (full without the LLM's key, an unknown provider) answers on the page in the model's words. The
# owner's alone on both faces: an agent's token has no command here to speak with (Authentication), and the model
# refuses an unattended voice of its own.
class Configurations::MemoryModesController < Configurations::BaseController
  include RefusedOnPage, MemoryChange

  command "memory.mode_set", on: :update, kind: :owner_act, ui: true, irreversible: true,
    params: { mode: { type: :string, required: true, enum: MemorySetup::MODES },
      provider: { type: :string, max: 60 }, secret: { type: :secret, max: 4_000 },
      base_url: { type: :string, max: 2_000 }, model: { type: :string, max: 200 },
      embeddings_provider: { type: :string, max: 60 }, embeddings_secret: { type: :secret, max: 4_000 } },
    example: { mode: "embed" }

  before_action :refuse_stray_keys

  def update
    had_models, left, late = MemorySetup.current.mental_models, MemorySetup.current.server_host, told_of_the_last
    setup = change_memory(mode: params[:mode], slots: { **llm_choice, **embeddings_choice })
    summary = t("configurations.memory_modes.update.done.#{setup.mode}", provider: told_provider(setup, "llm"), leaving: setup.leaving, server: setup.leaving.server, reading: Memory::Reading.new.in_short,
      pages: (t("configurations.memory_modes.update.pages_stay") if had_models && !setup.mental_models), job: told_next(setup)).squish
    summary = [ summary, t("configurations.memory_modes.update.left_other", host: left), late ].compact.join(" ") if left && !setup.elsewhere?

    respond_to do |format|
      format.html { redirect_to back_to(settings_memory_path), status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { mode: setup.mode, job: (Memory::SetupJobs.visible.last&.id if @applying) }, summary: } }
    end
  end

  private
    # A key that would go nowhere is said, never dropped: outside full mode there is no LLM to use one, and a key of the vectors is some
    # provider's. An empty field of the form is no key.
    def refuse_stray_keys
      if params[:secret].present? && params[:mode] != "full"
        raise Brain::Error::Validation.new(t("configurations.memory_modes.update.llm_key_only_full"), field: "secret")
      elsif params[:embeddings_secret].present? && params[:embeddings_provider].blank?
        raise Brain::Error::Validation.new(t("configurations.memory_modes.update.embeddings_key_of_whom"), field: "embeddings_provider")
      end
    end

    # Full mode carries the LLM slot's choice: its provider, a pasted key (blank keeps the one kept, and rides
    # `secret`, a filtered parameter, like the key form's), and, for a custom provider, its endpoint and model.
    # Another mode carries no slot choice: leaving full leaves the LLM.
    def llm_choice
      return {} unless params[:mode] == "full"

      choice = params.permit(:provider, :secret, :base_url, :model).to_h.compact_blank
      choice["key"] = choice.delete("secret") if choice["secret"]
      { "llm" => choice }
    end

    # The provider of the vectors, chosen with the mode where this computer cannot make them (P5-12). Left out, it stays.
    def embeddings_choice
      choice = { "provider" => params[:embeddings_provider], "key" => params[:embeddings_secret] }.compact_blank
      choice.any? ? { "embeddings" => choice } : {}
    end
end

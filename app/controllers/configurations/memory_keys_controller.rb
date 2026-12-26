# A memory slot's key, write-only (M-05, ADR-0004): pasted on Memória's line for the slot, or sent by an agent relaying
# the owner (the CLI reads it from stdin, never a flag). It goes through MemorySetup#configure, the one place a slot's
# key is kept, so it stays bound to the vendor and host the slot has now. Nothing answers it back: not the page, the
# JSON, the event or the log (`secret` is a filtered parameter), only "definida".
class Configurations::MemoryKeysController < Configurations::BaseController
  include RefusedOnPage

  command "settings.credential_set", on: :update, kind: :owner_act, scope: :credential, ui: true, irreversible: true,
    params: { secret: { type: :secret, required: true, max: 4_000 } }, example: { secret: "a chave colada pelo dono" }

  def update
    slot = MemorySetup::Catalog.slots.find { it == params[:slot] } or raise ActiveRecord::RecordNotFound
    secret = params.dig(:credential, :secret).to_s.strip
    raise Brain::Error::Usage.new(t("configurations.memory_keys.blank"), field: "secret") if secret.empty?

    MemorySetup.current.configure(slots: { slot => { "key" => secret } })
    summary = t("configurations.memory_keys.done", slot: t(slot, scope: "memory_setup.slots"))

    respond_to do |format|
      format.html { redirect_to back_to(settings_memory_path), status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { slot:, key: t("settings.secrets.set") }, summary: } }
    end
  end
end

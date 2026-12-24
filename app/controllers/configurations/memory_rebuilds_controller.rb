# The rebuild (P5-10b, spec/05 §2 and §7): the preview the owner confirms in the dialog (a read, in the frame, both
# faces), then the live job that clears the banks and sends everything again. The digest the preview showed rides
# the run, and a corpus that changed since is refused in the step, so the cost confirmed is the cost paid. A pasted
# key has no part in it; the only argument is the digest. The act wipes the banks' copies: irreversible, with the
# reason the dialog and the catalog say — what comes back is Brain's corpus, what is spent is the full-mode cost.
class Configurations::MemoryRebuildsController < Configurations::BaseController
  include RefusedOnPage

  # The example's digest is the demo corpus's own, pinned (CatalogParityTest succeeds with each example on the demo
  # fixtures); CatalogParityTest's guard test holds it true — the demo is fixed, and a corpus that ever changes
  # names the re-pin.
  command "memory.rebuild", on: :create, kind: :owner_act, ui: true, irreversible: true, gate: :confirm,
    params: { digest: { type: :string, required: true, max: 64 } },
    example: { digest: "a5ee2e54cdf79cdcc0ee71fd6af5f4ee0d5b900a4347b89e3ad7fa8deb339e7d" }

  def show
    @preview = Memory::Sync.new.preview

    respond_to do |format|
      format.html
      format.json { render json: { ok: true, data: preview_data, summary: @preview.cost_label } }
    end
  end

  def create
    run = Memory::SetupJobs.rebuild(params[:digest].to_s)
    summary = t("configurations.memory_rebuilds.create.started")

    respond_to do |format|
      format.html { redirect_to settings_memory_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { run: run.id }, summary: } }
    end
  end

  private
    def preview_data
      { mode: @preview.mode, documents: @preview.documents, characters: @preview.characters,
        tokens: @preview.tokens, cost: @preview.cost_label }
    end
end

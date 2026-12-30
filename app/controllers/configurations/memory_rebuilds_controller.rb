# The rebuild (P5-10b, spec/05 §2 and §7): the preview the owner confirms in the dialog (a read, in the frame, both
# faces), then the live job that clears the banks and sends everything again. The digest the preview showed rides
# the run, and a corpus that changed since is refused in the step, so the cost confirmed is the cost paid. A pasted
# key has no part in it; the only argument is the digest. Its undo takes the job out of the queue, and is refused once it
# began: the banks' copies are wiped by then, what comes back is Brain's corpus and what is spent is the full-mode cost,
# which the dialog says.
#
# It is also how the bank changes from one mode's reading to the other's (P5-13, Memory::Reading), so the plan says how each document is
# read, what leaves and to where. The server is asked what the bank has that Brain does not know before the gate's transaction, as no
# call runs inside one (Outbound).
class Configurations::MemoryRebuildsController < Configurations::BaseController
  include AsksMemoryProvider, RefusedOnPage

  skip_around_action :hold_gate

  # The example's digest is the demo corpus's own, pinned (CatalogParityTest succeeds with each example on the demo
  # fixtures); CatalogParityTest's guard test holds it true — the demo is fixed, and a corpus that ever changes
  # names the re-pin.
  command "memory.rebuild", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", gate: :confirm,
    params: { digest: { type: :string, code: true, required: true, max: 64 } },
    example: { digest: "a5ee2e54cdf79cdcc0ee71fd6af5f4ee0d5b900a4347b89e3ad7fa8deb339e7d" }

  def show
    @preview = Memory::Sync.new.then { it.preview(strangers: it.strangers) }
    @lines = plan_lines(@preview)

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
    # What the ticket binds: the banks as they stand at the gate — what each is sent again, and the cost the model
    # computed — the plan the owner saw in his dialog. A corpus that changed since the preview he confirmed is
    # refused in the job's step, so what he confirmed is what runs (spec/05 §2). The act writes more than its
    # params (a digest): it wipes the banks and sends the corpus again, at a cost.
    def gate_plan
      preview = Memory::Sync.new.preview(strangers: @strangers)
      documents = preview.documents

      Gate::Plan.new(lines: [
        (say("rebuild_memory", count: documents.fetch("memory", 0)) if documents.fetch("memory", 0).positive?),
        (say("rebuild_knowledge", count: documents.fetch("knowledge", 0)) if documents.fetch("knowledge", 0).positive?),
        *plan_lines(preview), say("rebuild_cost", cost: preview.cost_label), (Gate::Line.say("memory.rebuild.cost_covers") if preview.cost_covers)
      ].compact)
    end

    def prepare_gated_act
      @strangers = Memory::Sync.new.strangers
    end

    # What the page and the gate both say of it.
    def plan_lines(preview)
      leaving = MemorySetup.current.leaving

      [
        say(preview.mode == "full" ? "reads_full" : "reads_embed"),
        leaving.any? ? say("leaves", names: leaving.names) : say("stays"),
        (say("leaves_llm") if MemorySetup.current.egress.any? { it.slot == "llm" }),
        *Memory::Agreement.lines,
        (say("strangers", count: preview.strangers) if preview.strangers.positive?)
      ].compact
    end

    # The kind's own words say that the effect stays in Brain, and here a text may leave it, at a cost: this dialog is his yes to both.
    def gate_words = { when_text: t("configurations.memory_rebuilds.gates.when") }

    def say(key, **values) = Gate::Line.say("configurations.memory_rebuilds.gates.#{key}", **values)

    # What Desfazer reaches, and what it does not once the job began.
    def gate_warning
      Gate::Line.say("configurations.memory_rebuilds.gates.no_way_back")
    end

    def preview_data
      { mode: @preview.mode, documents: @preview.documents, characters: @preview.characters,
        tokens: @preview.tokens, cost: @preview.cost_label, cost_covers: @preview.cost_covers, strangers: @preview.strangers, digest: @preview.digest }
    end
end

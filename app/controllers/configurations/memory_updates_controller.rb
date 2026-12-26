# The memory server's Atualizar (P5-10h, spec/05 §1 and §7; Q-47 A): behind the confirm gate, so the owner reads two
# versions before his memory server restarts, and the ticket binds what he read (the plan below), so an image or a bank
# that changed since the dialog asks again. The act has no undo: the image the server ran stays on the machine and the
# archive stays in the data folder, and going back is the owner's restore, not an undo (Q-48 A).
#
# Where there is no update to make, the starter's own refusal is said on the page and no dialog opens (ADR-0003 #60
# item 3): `prepare_gated_act` asks the starter before the gate's transaction, on every call, so the words are the
# owner's before his dialog and again before his act. A relay cannot start it without the owner's literal words; an
# agent alone and an unattended run are refused by the starter's own checks, before any plan is worked out.
class Configurations::MemoryUpdatesController < Configurations::BaseController
  include RefusedOnPage

  # The starter's reach of the server is a call that leaves the machine, and no call runs inside a transaction (Outbound:
  # its egress row must outlive it, and a write would hold SQLite's one lock while the server answers). This controller's
  # callbacks load nothing, so the gate needs no outer transaction of `hold_gate`'s: the reach runs before the gate takes
  # its own (`prepare_gated_act`), and the plan, the act and its approval are held in that one.
  skip_around_action :hold_gate

  command "memory.update", on: :create, kind: :owner_act, ui: true, gate: :confirm, irreversible: true, params: {}, example: {}

  def create
    run = Memory::SetupJobs.update(reached: true)
    summary = t("configurations.memory_updates.create.started")

    respond_to do |format|
      format.html { redirect_to settings_memory_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { run: run.id }, summary: } }
    end
  end

  private
    # The starter's own refusals, in its own order — nothing to update, the server down, a job under way — on every
    # call, before the gate's transaction: the page shows the refusal in words and no dialog opens (a second press
    # while a job runs is refused at once, not after the owner read a plan), and the JSON face answers its code.
    def prepare_gated_act
      Memory::SetupJobs.available!
      Memory::SetupJobs.reach!
      Memory::SetupJobs.refuse_when_busy
    end

    # What the ticket binds: the plan the owner read (spec/05 §1) — the two images and the counts, Brain's own record
    # (the runtime state's file and the Bancos card's numbers, `Memory::Document`; the server's "before" counts are the
    # job's). Worked out from the database and the state's file alone, so it may be asked inside the gate's transaction
    # (`Memory::Overview` reads the server's cost as it is built, so not through it).
    def gate_plan
      Memory::SetupJobs.available!
      image = Memory::Runtime.new.state.image
      stored = Memory::Document.where(state: "stored").group(:bank).count

      Gate::Plan.new(lines: [
        Gate::Line.say("configurations.memory_updates.gates.image_now", image: Gate::Line.id(Memory::Runtime.short_image(image))),
        Gate::Line.say("configurations.memory_updates.gates.image_pinned",
          image: Gate::Line.id(Memory::Runtime.short_image(Memory::Runtime::Compose::PINNED_IMAGE))),
        Gate::Line.say("configurations.memory_updates.gates.exported_first",
          memory: stored.fetch("memory", 0), knowledge: stored.fetch("knowledge", 0)),
        Gate::Line.say("configurations.memory_updates.gates.restart"),
        Gate::Line.say("configurations.memory_updates.gates.restore_promise")
      ])
    end

    # Why there is no way back in the UI, said over the plan (Q-48 A): the catalog's own reason.
    def gate_warning
      Gate::Line.say("commands.irreversible.memory.update")
    end
end

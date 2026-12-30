# The memory server's Atualizar (P5-10h, spec/05 §1 and §7; Q-47 A): behind the confirm gate, so the owner reads two
# versions before his memory server restarts, and the ticket binds what he read (the plan below), so an image or a bank
# that changed since the dialog asks again. Its undo takes the job out of the queue, and is refused once it began: the
# image the server ran stays on the machine and the archive stays in the data folder, and going back is the owner's
# restore, not an undo (Q-48 A), which the dialog says.
#
# Where there is no update to make, the starter's own refusal is said on the page and no dialog opens (ADR-0003 #60
# item 3): `prepare_gated_act` asks the starter before the gate's transaction, on every call, so the words are the
# owner's before his dialog and again before his act. A relay cannot start it without the owner's literal words; an
# agent alone and an unattended run are refused by the starter's own checks, before any plan is worked out.
#
# A server too old to start has no copy to give (#406): the same button opens the same gate over another plan, an empty memory on
# this Brain's version with the old one kept (`way_to_update`, Memory::Renewal). The ticket binds that plan's lines, so a
# yes to one way is never a yes to the other.
class Configurations::MemoryUpdatesController < Configurations::BaseController
  include RefusedOnPage

  # The starter's reach of the server is a call that leaves the machine, and no call runs inside a transaction (Outbound:
  # its egress row must outlive it, and a write would hold SQLite's one lock while the server answers). This controller's
  # callbacks load nothing, so the gate needs no outer transaction of `hold_gate`'s: the reach runs before the gate takes
  # its own (`prepare_gated_act`), and the plan, the act and its approval are held in that one.
  skip_around_action :hold_gate

  command "memory.update", on: :create, kind: :owner_act, ui: true, gate: :confirm, inverse: "events.undo", params: {}, example: {}

  def create
    run = Memory::SetupJobs.update(way: @way)
    summary = t(renewal? ? "renewing" : "started", scope: "configurations.memory_updates.create")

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
      @way = Memory::SetupJobs.way_to_update
      Memory::SetupJobs.refuse_when_busy
    end

    # What the ticket binds: the plan the owner read (spec/05 §1) — the two images and the counts, Brain's own record
    # (the runtime state's file and the Bancos card's numbers, `Memory::Document`; the server's "before" counts are the
    # job's). Worked out from the database and the state's file alone, so it may be asked inside the gate's transaction.
    def gate_plan
      Memory::SetupJobs.available!
      image = Memory::Runtime.new.state.image

      Gate::Plan.new(lines: [
        Gate::Line.say("configurations.memory_updates.gates.image_now", image: Gate::Line.id(Memory::Runtime.short_image(image))),
        Gate::Line.say("configurations.memory_updates.gates.image_pinned",
          image: Gate::Line.id(Memory::Runtime.short_image(Memory::Runtime::Compose::PINNED_IMAGE))),
        *(renewal? ? renewal_lines : update_lines)
      ])
    end

    def update_lines
      stored = Memory::Document.told.where(state: "stored").group(:bank).count

      [
        Gate::Line.say("configurations.memory_updates.gates.exported_first",
          memory: stored.fetch("memory", 0), knowledge: stored.fetch("knowledge", 0)),
        Gate::Line.say("configurations.memory_updates.gates.restart"),
        Gate::Line.say("configurations.memory_updates.gates.restore_promise")
      ]
    end

    # With a server too old to start (#406): why no copy can be made, what stays, and what is sent again, to whom and at what cost. A
    # provider outside that refuses its key, or does not answer, stops any version, so it is the first thing he is asked to look at.
    def renewal_lines
      preview, leaving, providers = Memory::Sync.new.preview, MemorySetup.current.leaving, MemorySetup.current.keyed_providers

      [
        (Gate::Line.say("configurations.memory_updates.gates.renewal.check_first", names: providers.to_sentence) if providers.any?),
        Gate::Line.say("configurations.memory_updates.gates.renewal.no_copy"),
        Gate::Line.say("configurations.memory_updates.gates.renewal.empty"),
        Gate::Line.say("configurations.memory_updates.gates.renewal.sent",
          memory: preview.documents.fetch("memory", 0), knowledge: preview.documents.fetch("knowledge", 0), cost: preview.cost_label),
        (Gate::Line.say("memory.rebuild.cost_covers") if preview.cost_covers),
        *Memory::Agreement.lines,
        if leaving.any?
          Gate::Line.say("configurations.memory_updates.gates.renewal.leaves", names: leaving.names)
        else
          Gate::Line.say("configurations.memory_updates.gates.renewal.stays")
        end
      ].compact
    end

    # The act's own words where the catalog's, of an update that keeps a copy, would be false.
    def gate_words
      if renewal?
        { act: t("configurations.memory_updates.gates.renewal.act"), when_text: t("configurations.memory_updates.gates.renewal.when") }
      else
        super
      end
    end

    # Why there is no way back in the UI once the job began, said over the plan (Q-48 A).
    def gate_warning
      Gate::Line.say(renewal? ? "configurations.memory_updates.gates.renewal.warning" : "configurations.memory_updates.gates.no_way_back")
    end

    def renewal?
      @way == :renewal
    end
end

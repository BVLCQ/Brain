# A change of how memory runs, from Configurações › Memória or from the setup's step: his choice saved by
# MemorySetup#configure, then the live job that applies it to the server. A job under way is refused before anything is saved,
# so a refusal never leaves half of it done. In the setup, before the first install, there is no server to apply it to: the
# install reads what he saved.
module MemoryChange
  extend ActiveSupport::Concern

  private
    # `mode` left out is no choice of one (MemorySetup#mode_chosen?). With the memory's extension off nothing can create the server again:
    # no job starts, the notice says what it waits for, and it goes there as the extension comes back (Memory::SetupJobs.apply_missed).
    def change_memory(mode: nil, slots: {})
      Memory::SetupJobs.refuse_when_busy unless (mode || MemorySetup.current.mode) == "none"

      MemorySetup.current.configure(mode:, slots:).tap do |setup|
        @applying = setup.mode != "none" && !setup.elsewhere? && setup.unsupported.nil? && Memory.extension.present? && (Memory::SetupJobs.server_started? || Setup::Step.address(params[:return_to]).nil?)
        Memory::SetupJobs.apply if @applying
      end
    end

    # A key alone, applied the same way where the server here holds it, since it reads its keys only as it is created (#393): the
    # job, or nil where there is none to start. With the extension off the server keeps the one it was made with, and the notice says so
    # (told_waiting): the new one goes there as the extension comes back (Memory::SetupJobs.apply_missed).
    def change_memory_key(slot, key)
      held = refuse_key_when_busy(slot)

      MemorySetup.current.configure(slots: { slot => { "key" => key } })
      apply_memory_key if held
    end

    # Whether the server here holds the key of one of these slots, refused while a job is at work on it.
    def refuse_key_when_busy(*slots)
      slots.any? { Memory::EnvFile.new.holds_key_of?(it) }.tap { |held| Memory::SetupJobs.refuse_when_busy if held }
    end

    # Where his choice cannot run (P5-12) the key waits for the one he makes next, which starts the job.
    def apply_memory_key = (Memory::SetupJobs.apply if Memory::SetupJobs.server_started? && !Memory.elsewhere? && MemorySetup.current.unsupported.nil?)

    # Said of a key saved that the server here does not have yet, as his choice cannot run here or its extension is off; nil of any other.
    def told_waiting(slot)
      holder = Brain::Extensions.registry.memory_providers.find { Memory::EnvFile.new(provider: it).holds_key_of?(slot) }

      if holder && Memory::SetupJobs.server_started?
        MemorySetup.current.unsupported || t("configurations.memory_keys.waiting", extension: Brain::Extensions.registry.manifest(holder.extension).title)
      end
    end

    # Where a sync or a rebuild is sending to the server he is about to leave: what it has on its way may still get there, and is the last
    # (Memory::Sync::Errand). Asked before the press is done, for after it nobody can tell; nil where nothing was going.
    def told_of_the_last
      t("configurations.memory_other_servers.last_on_its_way", host: MemorySetup.current.server_host) if Memory.elsewhere? && Memory::Sync.at_work?
    end

    # A provider by its name, and an address of his own as the page calls it.
    def told_provider(setup, slot)
      if setup.vendor(slot)&.custom? then t("configurations.memory.slots.providers.custom")
      else setup.provider_of(slot).presence || t("configurations.memory.slots.none")
      end
    end

    # What happens next, for the notice: the job that applies it, the extension he has to turn on, or the install he has still to press for.
    def told_next(setup)
      if @applying then t("configurations.memory_modes.update.applying")
      elsif setup.unsupported then setup.unsupported
      elsif setup.mode == "none" then nil
      elsif Memory.extension.nil? then t(Memory::SetupJobs.server_started? ? "waiting" : "waiting_install", scope: "configurations.memory_modes.update")
      else t("setup.memory.install_next")
      end
    end
end

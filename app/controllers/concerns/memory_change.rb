# A change of how memory runs, from Configurações › Memória or from the setup's step: his choice saved by
# MemorySetup#configure, then the live job that applies it to the server. A job under way is refused before anything is saved,
# so a refusal never leaves half of it done. In the setup, before the first install, there is no server to apply it to: the
# install reads what he saved.
module MemoryChange
  extend ActiveSupport::Concern

  private
    def change_memory(mode: MemorySetup.current.mode, slots: {})
      Memory::SetupJobs.refuse_when_busy unless mode == "none"

      MemorySetup.current.configure(mode:, slots:).tap do |setup|
        @applying = setup.mode != "none" && (Memory::SetupJobs.server_started? || Setup::Step.address(params[:return_to]).nil?)
        Memory::SetupJobs.apply if @applying
      end
    end

    # What happens next, for the notice: the job that applies it, or the install he has still to press for.
    def told_next(setup)
      if @applying then t("configurations.memory_modes.update.applying")
      elsif setup.mode != "none" then t("setup.memory.install_next")
      end
    end
end

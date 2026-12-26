# "Conferir a máquina" on A máquina: a live job that only reads (Setup::MachineCheck), one at a time.
class Setup::MachineChecksController < Setup::BaseController
  include RefusedOnPage

  def create
    if Setup::MachineCheck.start
      redirect_to setup_step_path("maquina"), status: :see_other
    else
      redirect_to setup_step_path("maquina"), status: :see_other, alert: t("setup.machine_checks.create.running")
    end
  end
end

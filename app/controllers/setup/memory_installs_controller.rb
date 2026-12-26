# Instalar a memória (B-04): starts the live job that puts memory on this computer, each step on the card, and stays on the
# step. It is the page's button and no command: the system may ask for his password on his own screen, so only he presses it.
class Setup::MemoryInstallsController < Setup::BaseController
  include RefusedOnPage

  def create
    step = Setup.new.find("memoria") or raise ActiveRecord::RecordNotFound
    Setup::MemoryChoice.new.install
    redirect_to step.path, status: :see_other, notice: t("setup.memory_installs.create.started")
  end
end

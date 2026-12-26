# "Iniciar o Brain com o sistema" on A máquina: his in person, on this computer, and no command (Preference#set_login_start).
class Setup::LoginStartsController < Setup::BaseController
  include RefusedOnPage

  def update
    on = { "true" => true, "false" => false }[params.expect(:enabled)]
    return head :bad_request if on.nil?

    Preference.current.set_login_start(on)
    redirect_to setup_step_path("maquina"), status: :see_other, notice: notice_of(on)
  end

  private
    # Under WSL2 it is WSL's opening that starts Brain, not Windows' (Q-78).
    def notice_of(on)
      if !on
        t("setup.login_starts.update.off")
      elsif Health::Checks.machine.system_name == "wsl"
        t("setup.login_starts.update.on_wsl")
      else
        t("setup.login_starts.update.on")
      end
    end
end

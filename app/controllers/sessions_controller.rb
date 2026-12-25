# Trades the launcher's one-time code for the owner's session (spec/01 §8). The app icon opens this page, so the
# exchange answers a GET.
class SessionsController < ApplicationController
  allow_unauthenticated_access

  def create
    if LaunchCode.redeem(params[:code])
      keeping_setup_step { start_owner_session }
      redirect_to landing_path
    else
      request_authentication
    end
  end

  private
    # A new session starts empty, but for the step of the setup he saw last in this browser: a step's key and nothing else.
    def keeping_setup_step
      step = session[Setup::BaseController::LAST_STEP]
      yield
      session[Setup::BaseController::LAST_STEP] = step if Setup.known?(step)
    end

    # The one page the launcher may name is Atualização, where the icon sends the owner after an update ran. A Brain that
    # has not met its owner opens on the setup (spec/08 §4); Início itself never sends him there, so he can leave it.
    def landing_path
      if params[:to] == "update"
        settings_update_path
      elsif Setup.first_run?
        setup_path
      else
        "/"
      end
    end
end

# Trades the launcher's one-time code for the owner's session (spec/01 §8). The app icon opens this page, so the
# exchange answers a GET.
class SessionsController < ApplicationController
  allow_unauthenticated_access
  before_action :arrive_from_brain, only: :create

  def create
    redeemed = LaunchCode.redeem(params[:code])

    if Demo.inside? && session[:owner]
      # "Abrir a demo" pressed again: he is in, and a new session would leave the demo's other tabs with forms it refuses.
      redirect_to landing_path
    elsif redeemed
      keeping_setup_step { start_owner_session }
      redirect_to landing_path
    else
      request_authentication
    end
  end

  private
    # A browser that comes from elsewhere (under WSL2, from the launcher's page, a file) sends no SameSite=Strict cookie, not even the one
    # this answer would set, with the redirect that follows. So the page opens itself once more, from Brain, before the code is spent.
    def arrive_from_brain
      if request.headers["Sec-Fetch-Site"] == "cross-site"
        no_store
        response.headers["referrer-policy"] = "no-referrer"
        render :arriving, layout: false, formats: :html
      end
    end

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

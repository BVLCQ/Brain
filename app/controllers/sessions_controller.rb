# Trades the launcher's one-time code for the owner's session (spec/01 §8). The app icon opens this page, so the
# exchange answers a GET.
class SessionsController < ApplicationController
  allow_unauthenticated_access

  def create
    if LaunchCode.redeem(params[:code])
      start_owner_session
      # The one page the launcher may name: Atualização, where the icon sends the owner after an update ran.
      redirect_to(params[:to] == "update" ? settings_update_path : "/")
    else
      request_authentication
    end
  end
end

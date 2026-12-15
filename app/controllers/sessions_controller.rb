# Trades the launcher's one-time code for the owner's session (spec/01 §8). The app icon opens this page, so the
# exchange answers a GET.
class SessionsController < ApplicationController
  allow_unauthenticated_access

  def create
    if LaunchCode.redeem(params[:code])
      start_owner_session
      redirect_to "/"
    else
      request_authentication
    end
  end
end

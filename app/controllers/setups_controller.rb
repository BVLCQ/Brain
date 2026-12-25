# The setup wizard's address (spec/08 §4): it goes to the step to resume at, and shows no page of its own.
class SetupsController < ApplicationController
  def show
    flash.keep
    redirect_to Setup.new.resume(session[Setup::BaseController::LAST_STEP]).path, status: :see_other
  end
end

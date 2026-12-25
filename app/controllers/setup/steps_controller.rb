# A step's page. A step that is not there (an extension gone off since, an address nobody has) goes to the one to resume at.
class Setup::StepsController < Setup::BaseController
  def show
    @setup = Setup.new

    if (step = @setup.find(params[:step]))
      session[LAST_STEP] = step.key unless prefetched?
      load_step step
    else
      flash.keep
      redirect_to setup_path, status: :see_other
    end
  end

  private
    # Turbo reads a link's page when the pointer rests on it: he has not seen that step.
    def prefetched?
      request.headers["X-Sec-Purpose"] == "prefetch"
    end
end

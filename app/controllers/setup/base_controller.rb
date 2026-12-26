# A step of the setup wizard on screen, in the wizard's own frame (layouts/setup), outside the shell. Its pages answer the
# owner's session alone. An agent has the commands of what a step writes, and none for who the owner is (ADR-0031).
class Setup::BaseController < ApplicationController
  # The step he saw last, in his session: where "Sair e continuar depois" comes back to.
  LAST_STEP = "setup_step".freeze

  layout "setup"

  private
    def load_step(step, introduction: nil)
      @step = step
      @settled = @setup.steps.index_with { @setup.settled?(it) }

      case step.key
      when "inicio" then load_beginnings
      when "voce" then load_week(introduction)
      when "app" then @browser = BrowserName.of(request)
      end
    end

    # The way to begin that Continuar takes: the one he chose (`caminho`), or none, which is a new Brain.
    def load_beginnings
      @chosen = @setup.beginnings.find { it.key == params[:caminho] }
      @activation = Extension::Activation.new(@chosen.entry.extension) if @chosen
    end

    def load_week(introduction)
      @introduction = introduction || Setup::Introduction.current
      @shifts = Shift.ordered.to_a
      @week = @shifts.flat_map(&:stretches).group_by(&:first)
      @zone = Current.zone
    end
end

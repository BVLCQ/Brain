# Continuar on Seu agente. Conectar and Testar agora are Agentes' own (AgentScoped), so nothing is written here but the end of
# the task a skip left, once the agent he picked is connected. While that one is being connected he may go on (E-12), and the
# task waits.
class Setup::AgentsController < Setup::BaseController
  def create
    @setup = Setup.new
    step = @setup.find("agente")
    load_step step

    if @agents.connected?
      closed = Setup::Skip.new(step).settle
      redirect_to onward_path(step), status: :see_other, notice: closed.map { t("setup.answers.create.closed", code: it.code) }.join(" ").presence
    elsif @agents.busy?
      redirect_to onward_path(step), status: :see_other, notice: under_way(@setup.line(step).task)
    else
      @missing = still_to_do(step)
      render "setup/steps/show", status: :unprocessable_entity
    end
  end

  private
    def under_way(task)
      task ? t("setup.agents.create.under_way_skipped", code: task.code) : t("setup.agents.create.under_way")
    end

    # With another agent connected there is nothing to skip: he goes back to that one.
    def still_to_do(step)
      what = t(@agents.missing, scope: "setup.agent.missing", agent: @agents.entry&.name)
      t(@setup.settled?(step) ? "setup.agent.missing_or_back" : "setup.agent.missing_or_skip", what:)
    end
end

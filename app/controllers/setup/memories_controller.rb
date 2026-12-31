# Continuar on Memória. How memory runs, and its keys, are written by Configurações › Memória's own commands, which come back
# here (`return_to`); the install is Setup::MemoryInstallsController's. So nothing is written here but the end of the task a
# skip left, once he chose to have no memory or it answers. While the job runs he may go on (E-12), and after one that failed
# or stopped too (his pick of `inst-falha`): the notice says where it stands, and the step and the task wait.
class Setup::MemoriesController < Setup::BaseController
  def create
    @setup = Setup.new
    step = @setup.find("memoria") or return redirect_to(setup_path, status: :see_other)
    load_step step

    case @memory.standing
    when :off, :working
      closed = Setup::Skip.new(step).settle
      redirect_to onward_path(step), status: :see_other, notice: closed.map { t("setup.answers.create.closed", code: it.code) }.join(" ").presence
    when :under_way, :down, :failed, :interrupted, :canceled
      redirect_to onward_path(step), status: :see_other, notice: meanwhile(@setup.line(step).task)
    else
      @missing = t(@broken ? :broken : @memory.standing, scope: "setup.memory.missing")
      render "setup/steps/show", status: :unprocessable_entity
    end
  end

  private
    # What he leaves behind: the job at work, one that did not end well, or a server that did not answer.
    def meanwhile(task)
      [ t(@memory.standing.in?(%i[ under_way down ]) ? @memory.standing : :unready, scope: "setup.memories.create"), (t("setup.memories.create.skipped", code: task.code) if task) ].compact.join(" ")
    end
end

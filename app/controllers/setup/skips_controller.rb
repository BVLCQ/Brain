# Pular (`u`) on a step that carries what only the owner knows (U6): it leaves one task of his (Setup::Skip) and goes on. It
# is a button of the wizard and no command: an agent opens a task with `actions.open`.
class Setup::SkipsController < Setup::BaseController
  include RefusedOnPage

  def create
    @setup = Setup.new
    step = @setup.steps.find { it.key == params[:step] && it.skippable? } or raise ActiveRecord::RecordNotFound
    task = Setup::Skip.new(step).open

    redirect_to onward_path(step), status: :see_other, notice: t("setup.skips.create.done", code: task.code, title: task.title)
  end
end

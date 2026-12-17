# A repository on Repositórios (G-04): followed by its folder, taken away with Tirar. Each change is the present
# owner's (spec/07 §7), and the page shows the folder's name, never its path (L-07).
class Configurations::RepositoryEntriesController < Configurations::BaseController
  include RefusedOnPage

  command "settings.repository_add", on: :create, kind: :owner_act, scope: :repository, ui: true, inverse: "events.undo",
    params: { path: { type: :string, required: true, max: 1_000 } }, example: { path: "~/Github/forno-e-farinha" }
  command "settings.repository_remove", on: :destroy, kind: :owner_act, ui: true, inverse: "events.undo", example: {}

  def create
    @repository = Repository.add(path: params.require(:repository)[:path])
    respond_with t("configurations.repository_entries.create.done", name: @repository.name), status: :created
  end

  def destroy
    @repository = Repository.find(params[:id]).tap(&:remove)
    respond_with t("configurations.repository_entries.destroy.done", name: @repository.name)
  end

  private
    def respond_with(summary, status: :ok)
      respond_to do |format|
        format.html { redirect_to settings_repositories_path, status: :see_other, notice: summary }
        format.json { render json: { ok: true, data: { repository: { id: @repository.id, name: @repository.name } }, summary: }, status: }
      end
    end
end

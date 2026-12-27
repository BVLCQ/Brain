# The folder one goal's exports go to (P6-04, C-09), on the goal's Exportar tab: Trocar, and Usar a geral. His in person alone, as
# the general one is (ADR-0025's reading): no command, so no agent has a way to name a folder, and the model refuses every other
# voice too. A folder that cannot take the files is said beside its field, with what he typed still there.
class Goals::ExportFoldersController < ApplicationController
  include GoalPage

  def update
    goal = Goal.find_by_code!(params[:goal_id])
    goal.change_export_folder(typed)
    redirect_to goal_path(goal, aba: "exportar"), status: :see_other, notice: said(goal)
  rescue Export::Refused => refused
    @folder_refusal, @folder_typed = refused.message, typed
    load_goal_page(goal.code, tab: "exportar")
    render "goals/show", status: :unprocessable_entity
  end

  private
    def said(goal)
      if goal.export_folder
        t("goals.export_folders.update.own", code: goal.code, name: File.basename(goal.export_folder))
      else
        t("goals.export_folders.update.general", code: goal.code)
      end
    end

    def typed = params.expect(goal: [ :export_folder ])[:export_folder].to_s
end

# The folder the exports go to when a goal has none of its own (P6-08, C-09; Q-50), on Portas › Exportações, its one editor: Trocar, and
# Usar a pasta do Brain. His in person alone (ADR-0025's reading), as a goal's is: no command, so no agent has a way to name a folder, and
# the model refuses every other voice too. A folder that cannot take the files is said beside its field, with what he typed still there.
class Configurations::ExportFoldersController < Configurations::BaseController
  include DoorsPage

  def update
    Preference.current.change_export_folder(typed)
    redirect_to settings_doors_path(porta: "exports"), status: :see_other, notice: said
  rescue Export::Refused => refused
    @folder_refusal, @folder_typed = refused.message, typed
    load_doors("exports")
    render "configurations/doors/show", status: :unprocessable_entity
  end

  private
    def said
      if (folder = Export::Defaults.current.folder)
        t("configurations.export_folders.update.chosen", name: File.basename(folder))
      else
        t("configurations.export_folders.update.own")
      end
    end

    def typed = params.expect(exports: [ :export_folder ])[:export_folder].to_s
end

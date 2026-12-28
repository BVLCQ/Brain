# "Apagar a cópia", on the import's report (P9-01d, Q-111 A): the temporary copy of his Brain 2 that an import that does not match kept.
# One press, with no gate: all that was in it came from his own folder, and what he did is on record, with why it has no undo.
class Configurations::ImportCopiesController < Configurations::BaseController
  def destroy
    left = Brain2::Import.delete_copy
    told = left.zero? ? { notice: t("configurations.imports.report_body.copy.deleted") } : { alert: t("configurations.imports.report_body.copy.stayed", count: left) }

    redirect_to report_settings_instance_import_path, status: :see_other, **told
  end
end

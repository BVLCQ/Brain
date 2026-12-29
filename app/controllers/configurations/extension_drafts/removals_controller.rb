# Taking a draft away for good (P7-06d): `new` says what goes and what stays, and `create` deletes the files that dialog was of, and no others.
class Configurations::ExtensionDrafts::RemovalsController < Configurations::ExtensionDrafts::BaseController
  def new
    set_drafts
  end

  def create
    draft.remove(shown: params[:shown])
    redirect_to settings_extension_request_path, status: :see_other, notice: t("configurations.extension_drafts.removals.create.done", name: draft_name)
  end
end

# "Abrir o …" in a problem of the way (Phone::Look::Open): the owner's own program, opened on this computer by his press.
class Configurations::PhoneProgramsController < Configurations::BaseController
  include RefusedOnPage

  def create
    name = params[:extension].to_s
    Current.set(opening_program: name) { Phone::Way.open_program(name) }
    redirect_to settings_phones_path, status: :see_other, notice: t("configurations.phone_programs.create.opened")
  rescue Brain::Error, ActiveRecord::RecordInvalid
    raise
  rescue Phone::Way::Failed
    redirect_to settings_phones_path, status: :see_other, alert: t("configurations.phone_programs.create.failed")
  end
end

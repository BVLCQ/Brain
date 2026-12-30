# Tirar o acesso de todos: each phone that is in, or could be again.
class Configurations::PhoneAccessesController < Configurations::BaseController
  include RefusedOnPage

  def destroy
    Device.take_all_away
    redirect_to settings_phones_path, status: :see_other, notice: t("configurations.phone_accesses.destroy.taken_away")
  end
end

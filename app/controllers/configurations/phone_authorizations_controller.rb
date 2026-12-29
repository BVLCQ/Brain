# "É este, autorizar" (ADR-0035 item 7): lets in the phone whose number he was shown, and no other.
class Configurations::PhoneAuthorizationsController < Configurations::BaseController
  include RefusedOnPage

  def create
    waiting = Device.waiting or raise Brain::Error::Validation.new(t("phones.refusals.pairing_over"), field: "number")
    waiting.let_in(number: params[:number])
    redirect_to settings_phone_pairing_path, status: :see_other, notice: t("configurations.phone_authorizations.create.authorized", name: waiting.name)
  end
end

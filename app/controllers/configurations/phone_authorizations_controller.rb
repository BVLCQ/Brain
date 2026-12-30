# "É este, autorizar" (ADR-0035 item 7): lets in the phone whose number he was shown, and no other, by the name he gave it.
class Configurations::PhoneAuthorizationsController < Configurations::BaseController
  include RefusedOnPage

  def create
    waiting = Device.waiting if Phone::Way.open
    raise Brain::Error::Validation.new(t("phones.refusals.pairing_over"), field: "number") unless waiting && waiting.id == params[:id].to_i

    Current.set(letting_in: waiting.id) { waiting.let_in(number: params[:number].to_s, name: params[:name].to_s) }
    redirect_to settings_phones_path, status: :see_other, notice: t("configurations.phone_authorizations.create.authorized", name: waiting.name)
  end
end

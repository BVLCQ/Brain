# Autorizar um celular, at the computer (ADR-0035 item 7): a new code, and what ends it.
class Configurations::PhonePairingsController < Configurations::BaseController
  include RefusedOnPage

  def create
    raise Brain::Error::Validation.new(t("phones.refusals.closed"), field: "way") unless Phone::Way.open

    Device.start_pairing
    redirect_to settings_phones_path, status: :see_other
  end

  # Cancelar, Agora não, and "Não é o meu": only the pairing the page showed him, since another window may have a newer one.
  def destroy
    Device.refuse_unless_in_person
    Device.forget_pairing(params.expect(:id).to_i)
    redirect_to settings_phones_path, status: :see_other, notice: (t("configurations.phone_pairings.destroy.refused") if params[:refused])
  end
end

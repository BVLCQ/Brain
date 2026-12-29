# Authorising a phone, at the computer (ADR-0035 item 7): the code the phone offers, then the number both screens show. The
# plainest page that does it; Configurações › Celular (P8-16) takes its place.
class Configurations::PhonePairingsController < Configurations::BaseController
  include RefusedOnPage

  def show
    response.headers["Cache-Control"] = "no-store"
    @way = Phone::Way.open
    @waiting = Device.waiting if @way
    @ended = Device.why_ended if @way
  end

  def create
    raise Brain::Error::Validation.new(t("phones.refusals.closed"), field: "way") unless Phone::Way.open

    Device.start_pairing
    redirect_to settings_phone_pairing_path, status: :see_other
  end

  def destroy
    Device.refuse_unless_in_person
    Device.forget_pairing
    redirect_to settings_phone_pairing_path, status: :see_other
  end
end

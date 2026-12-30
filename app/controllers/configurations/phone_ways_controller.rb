# The switch of the way his phones come by: his alone, at the computer (Phone::Way). What the extension could not do is said in words, with
# the door closed in every case.
class Configurations::PhoneWaysController < Configurations::BaseController
  include RefusedOnPage

  def create
    way = Phone::Way.turn_on(params[:extension].to_s, accepted: params[:accepted].presence)
    redirect_to settings_phones_path, status: :see_other, notice: t("configurations.phone_ways.create.opened", address: way.authority)
  rescue Phone::Way::Refused => refused
    response.headers["Cache-Control"] = "no-store"
    @phones = Configurations::Phones.new(asked: params[:extension], look: refused.look)
    render "configurations/phones/show", status: :unprocessable_entity
  rescue Brain::Error, ActiveRecord::RecordInvalid
    raise
  rescue StandardError => error
    Rails.error.report(error, handled: true, context: { phone_way: params[:extension].to_s }) unless error.is_a?(Phone::Way::Failed)
    redirect_to settings_phones_path, status: :see_other, alert: t("configurations.phone_ways.create.failed")
  end

  # Also what asks again for an address that an earlier try could not take back.
  def destroy
    was_open = (Phone::Way.kept || Phone::Way.resting).present?
    outcome = Phone::Way.turn_off ? { notice: was_open ? t("configurations.phone_ways.destroy.closed") : t("configurations.phone_ways.destroy.taken_back") } : { alert: t("configurations.phone_ways.destroy.left_on") }
    redirect_to settings_phones_path, status: :see_other, **outcome
  end
end

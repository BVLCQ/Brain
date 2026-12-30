# His phones: what an agent reads of them, never how one gets in (`settings.phones`), and the name and the access, which he alone changes, at
# the computer.
class Configurations::PhoneDevicesController < Configurations::BaseController
  include RefusedOnPage

  command "settings.phones", on: :index, kind: :read, ui: false, example: {}

  def index
    @phones = Configurations::Phones.new

    respond_to do |format|
      format.json { render :index, layout: "command" }
    end
  end

  def update
    device = Device.listed.find(params[:id])
    device.rename(params[:name].to_s)
    redirect_to settings_phones_path, status: :see_other, notice: t("configurations.phone_devices.update.renamed", name: device.name)
  end

  def destroy
    device = Device.listed.find(params[:id])
    device.take_away
    redirect_to settings_phones_path, status: :see_other, notice: t("configurations.phone_devices.destroy.taken_away", name: device.name)
  end
end

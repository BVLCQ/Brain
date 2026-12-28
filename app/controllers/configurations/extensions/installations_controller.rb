# Installing an extension of the catalog (P7-06; the owner's pick A of `ext-instalar`, "Quatro quadros"). `new` says, over the store, what it
# may do before anything of it comes; `create` installs the commit and the digest that dialog showed, and turns it on in the same press
# when its button said so and nothing is left for him to read or answer. Otherwise the dialog that turns it on follows, with its text whole.
class Configurations::Extensions::InstallationsController < Configurations::BaseController
  include OverStore

  rescue_from Brain::Error, with: :refuse

  def new
    set_store
    @card = Extension::Store.card(params[:extension_name])
  end

  def create
    name = params[:extension_name]
    Extension::Installation.new(name, sha: params[:sha].to_s, digest: params[:digest].to_s).call
    activation = Extension::Activation.new(name)
    title = Brain::Extensions.registry.shown_title(name)

    if params[:turn_on] == "1" && activation.by_itself?
      Extension.turn_on(name, reads: activation.reads)
      redirect_to settings_extension_store_path, status: :see_other, notice: t("configurations.extension_stores.installed.on", title:)
    else
      redirect_to new_settings_extension_activation_path(name, return_to: settings_extension_store_path), status: :see_other, notice: t("configurations.extension_stores.installed.off", title:)
    end
  end

  private
    def refuse(refusal) = redirect_to(settings_extension_store_path, status: :see_other, alert: refusal.message)
end

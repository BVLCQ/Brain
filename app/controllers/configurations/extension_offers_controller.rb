# Installing from a folder of his or a Git address (P7-06b), over Instaladas. `create` reads the place he named, once, by his press; `show`
# is the dialog of what was read, which asks nothing of anybody and is nowhere's but this page's; what installs it is ExtensionOffers::InstallationsController.
class Configurations::ExtensionOffersController < Configurations::BaseController
  include OverExtensions

  # A refusal comes back over the form, with what he wrote still in it. It is answered here, since the log would have its words.
  def create
    offer = params[:again] ? Extension::Offer.again(params[:again].to_s) : Extension::Offer.take(params[:extension_source].to_s)
    redirect_to settings_extension_offer_path(offer), status: :see_other
  rescue Brain::Error => refusal
    @offer_refusal, @offer_source = refusal.message, params[:extension_source].to_s
    set_list
    render "configurations/extensions/index", status: :unprocessable_entity
  end

  def show
    set_list
    @offer = Extension::Offer.find(params[:token])
    @card = @offer&.card
    @back_on, @namesake, @kept = @offer&.back_on?, @offer&.namesake?, @offer&.kept
    @aside = @card&.again && Extension::Shelf.there?(@card.name)
  end
end

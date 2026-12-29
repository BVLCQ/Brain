# Installing from a folder of his or a Git address (P7-06b), over Instaladas. `create` reads the place he named, once, by his press; `show`
# is the dialog of what was read, which asks nothing of anybody and is nowhere's but this page's; what installs it is ExtensionOffers::InstallationsController.
# A draft of his agent's comes in the same way (P7-06d), over Criar com seu agente (`rascunho`), where its button is.
class Configurations::ExtensionOffersController < Configurations::BaseController
  include OverExtensions, OverStore, OverDrafts

  # A refusal comes back over the form, with what he wrote still in it, or on the card whose button he pressed to update it. It is answered here, since the log would have its words.
  def create
    @on = Extension.on.pluck(:name)
    offer = read_place
    redirect_to settings_extension_offer_path(offer, rascunho: draft_name), status: :see_other, notice: turned_off
  rescue Brain::Error => refusal
    @offer_refusal, @offer_source = [ refusal.message, turned_off ].compact.join(" "), params[:extension_source].to_s
    return show_drafts(status: :unprocessable_entity) if draft_name

    set_list
    @offer_refused_card = @list.cards.map(&:name).find { it == params[:newer] }
    render "configurations/extensions/index", status: :unprocessable_entity
  end

  def show
    draft_name ? set_drafts : set_list
    @back = draft_name ? draft_page : settings_extensions_path
    @offer = Extension::Offer.find(params[:token])
    @card = @offer&.card
    @back_on, @namesake, @kept, @difference = @offer&.back_on?, @offer&.namesake?, @offer&.kept, @offer&.difference
    @aside = @offer&.sets_aside?
    @export = export_offered if @difference&.hides?
  end

  private
    # The address he wrote; or a draft of his agent's; or, of one he has, the place it came from: as he has it (`again`), or as it is now (`newer`).
    def read_place
      if params.key?(:rascunho) then Extension::Offer.take((Extension::Draft.find(draft_name) || Brain::Extensions::Declarative.refuse(:draft_gone)).path.to_s)
      elsif params[:newer] then Extension::Offer.newer(params[:newer].to_s)
      elsif params[:again] then Extension::Offer.again(params[:again].to_s)
      else Extension::Offer.take(params[:extension_source].to_s)
      end
    end

    # What the box of the export is of, by its title as he has it.
    def export_offered
      titles = [ Brain::Extensions.registry.shown_title(@offer.name) ]
      Extension::Records.new(@offer.name).too_big? ? { titles: [], too_big: titles } : { titles:, too_big: [] }
    end

    # What went off with a reading of the catalog is told, whatever came of the rest.
    def turned_off = (turned_off_words(@on - Extension.on.pluck(:name)) if params[:newer])
end

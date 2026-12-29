# Installing an extension of the catalog (P7-06; the owner's pick A of `ext-instalar`, "Quatro quadros"). `new` says, over the store, what it
# may do before anything of it comes; `create` installs the entry that dialog showed, by the fingerprint of all it said, and turns it on in the
# same press when its button said so and nothing is left for him to read or answer, with the reads that dialog showed. Otherwise the dialog
# that turns it on follows, with its text whole. One he had already comes back with its switch as he left it.
class Configurations::Extensions::InstallationsController < Configurations::BaseController
  include OverStore

  rescue_from Brain::Error, with: :refuse

  def new
    set_store
    @card = Extension::Store.card(params[:extension_name])
    @kept = Extension::Kept.of(@card.name, Extension::Installable::CATALOG) if @card
    @back_on = Extension.switched_on.exists?(name: @card&.name)
    @aside = @card&.again && Extension::Shelf.there?(@card.name)
  end

  def create
    @installation = installation
    name = @installation.call.name
    activation = Extension::Activation.new(name)

    if @installation.update?
      updated(name, activation)
    elsif @installation.again?
      go_back(Brain::Extensions.on?(name) ? :again_on : :again_off, name)
    elsif params[:turn_on] == "1" && activation.by_itself?
      Extension.turn_on(name, reads: @installation.reads)
      go_back(:on, name)
    else
      redirect_to new_settings_extension_activation_path(name, return_to: back), status: :see_other, notice: said(:off, name)
    end
  end

  private
    def installation = Extension::Installation.new(params[:extension_name], shown: params[:shown], takes_records: takes_records?)
    def takes_records? = params[:take_records] == "1"
    def back = settings_extension_store_path

    # One that is on stays on, or works again when it had not loaded. What it asks for beyond what he had accepted has the dialog that shows it, at once.
    def updated(name, activation)
      if activation.asks_again?
        redirect_to new_settings_extension_activation_path(name, return_to: back), status: :see_other, notice: said(@installation.comes_back? ? :restored_asks : :updated_asks, name)
      else
        go_back(if !activation.on? then :updated_off elsif @installation.comes_back? then :restored_on else :updated_on end, name)
      end
    end

    def go_back(outcome, name) = redirect_to(back, status: :see_other, notice: said(outcome, name))

    def said(outcome, name)
      [ t(outcome, scope: "configurations.extension_stores.installed", title: Brain::Extensions.registry.shown_title(name)),
        (t("configurations.extension_stores.set_aside", path: Extension::Shelf.written(@installation.set_aside)) if @installation.set_aside), turned_off_words(@installation.turned_off), Extension::Records.said(@installation.exports) ].compact.join(" ")
    end

    # What the catalog turned off when it was read is told whether or not the install went on.
    def refuse(refusal)
      redirect_to back, status: :see_other, alert: [ refusal.message, turned_off_words(@installation&.turned_off), Extension::Records.said(@installation&.exports.to_a) ].compact.join(" ")
    end
end

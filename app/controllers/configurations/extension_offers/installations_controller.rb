# His press on the dialog of an offer (P7-06b): what it showed is installed, by the fingerprint of all it said, as one of the catalog is.
class Configurations::ExtensionOffers::InstallationsController < Configurations::Extensions::InstallationsController
  include OverDrafts

  private
    def installation
      offer = Extension::Offer.find(params[:extension_offer_token]) || Brain::Extensions::Declarative.refuse(:offer_gone)
      offer.installation(shown: params[:shown], takes_records: takes_records?, export: params[:export_records] == "1")
    end

    def back = draft_name ? draft_page : settings_extensions_path
end

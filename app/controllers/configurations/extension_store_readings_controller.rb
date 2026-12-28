# His press that reads the catalog now (P7-06): the list of the removed, which turns off what it names, and the index.
class Configurations::ExtensionStoreReadingsController < Configurations::BaseController
  include RefusedOnPage, OverStore

  def create
    off = Extension::Catalog.read_now
    words = [ outcome, turned_off_words(off) ].compact.join(" ")
    redirect_to settings_extension_store_path, status: :see_other, (Extension::Catalog.error ? :alert : :notice) => words
  end

  private
    def outcome
      if (error = Extension::Catalog.error)
        t(error, scope: "configurations.extension_stores.read.errors")
      else
        t("configurations.extension_stores.read.done", count: Extension::Catalog.entries.size)
      end
    end
end

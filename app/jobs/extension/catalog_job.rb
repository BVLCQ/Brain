# Holds the catalog's list of removed extensions, and reads it again once a day (config/recurring.yml, Extension::Catalog). It is
# Brain's own step, never the owner's. The packages he was shown and
# did not install go by it too.
class Extension::CatalogJob < ApplicationJob
  queue_as :background

  def perform
    Extension::Catalog.tick
    Extension::Shelf.catch_up
    Extension::Offer.sweep
  end
end

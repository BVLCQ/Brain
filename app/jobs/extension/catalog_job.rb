# Holds the catalog's list of removed extensions, and reads it again once a day (config/recurring.yml, Extension::Catalog). It is
# Brain's own step, never the owner's.
class Extension::CatalogJob < ApplicationJob
  queue_as :background

  def perform
    Extension::Catalog.tick
    Extension::Shelf.catch_up
  end
end

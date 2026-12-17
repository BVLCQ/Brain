# Fontes (G-03; the owner's pick C of `cfg-fontes`, "Agrupada pela extensão"): only the sources listed here are ever
# read, each over its own window, grouped by the extension that reads its kind, with Nova fonte (n) on top.
class Configurations::SourcesController < Configurations::BaseController
  def show
    @sources = Source.order(:kind, :key).to_a
    @extensions_on = Source::EXTENSIONS.values.uniq.select { Brain::Extensions.on?(it) }
  end
end

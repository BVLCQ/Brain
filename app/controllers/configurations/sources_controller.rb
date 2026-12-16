# Fontes (G-03): only the sources listed here are ever read, each over its own window.
class Configurations::SourcesController < Configurations::BaseController
  def show
    @sources = Source.order(:kind, :key).to_a
  end
end

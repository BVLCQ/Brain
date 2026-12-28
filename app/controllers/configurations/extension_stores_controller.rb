# Configurações › Extensões › Loja (N-04, spec/11 §9; the owner's pick A of `ext-loja`): what the catalog has and what ships with Brain, by
# search and category. A page of what was read before: opening it, or resting the pointer over its link, asks nothing of the network.
class Configurations::ExtensionStoresController < Configurations::BaseController
  include OverStore

  def show = set_store
end

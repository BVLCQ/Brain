# Configurações › Extensões (spec/11 §9; the owner's pick B of `ext-instaladas`): every extension the release brings and
# every one installed, in cards by category, each with its switch, its chain, its doors' consent and its errors with
# their fixes; and developer mode (N-06). The owner's alone, like every page.
class Configurations::ExtensionsController < Configurations::BaseController
  include OverExtensions

  def index
    set_list

    respond_to do |format|
      format.html
      format.json { render json: { ok: true, data: { extensions: @list.cards.map(&:to_h) } } }
    end
  end
end

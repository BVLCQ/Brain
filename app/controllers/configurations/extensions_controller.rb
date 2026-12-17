# Configurações › Extensões (spec/11 §9; the owner's pick B of `ext-instaladas`): every extension the release brings and
# every one installed, in cards by category, each with its switch, its chain, its doors' consent and its errors with
# their fixes; and developer mode (N-06). The owner's alone, like every page.
class Configurations::ExtensionsController < Configurations::BaseController
  def index
    set_list

    respond_to do |format|
      format.html
      format.json { render json: { ok: true, data: { extensions: @list.cards.map(&:to_h) } } }
    end
  end

  private
    def set_list
      @list = Extension::InstalledList.new(review_queue: @shell&.review_queue)
      @officials, @others = @list.officials_by_category, @list.others
      @developer_mode = Preference.current.developer_mode
      @running = Extension::Natives.running
    end
end

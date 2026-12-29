# Turning an extension off (spec/11 §5.6; the owner's pick B of `ext-desligar`, before and after). `new` shows, over the
# list, what turns off with it, what stays on with less, and its pending Revisão items, counted (O-06). `create` turns
# them off, dependents first, and says what left the queue to wait for it. Nothing is deleted (R14), and its doors keep
# their consent for when it comes back (O-07).
class Configurations::Extensions::DeactivationsController < Configurations::BaseController
  command "settings.extension_off", on: :create, kind: :fact, owner_word: "closes, the safe side (R15): nothing of his is deleted, and a door he consented to only closes with it",
    inverse: "settings.extension_on", ui: true, params: Brain::Commands::Declaration::PROVENANCE, example: {}

  include OverExtensions

  before_action :set_deactivation

  def new
    set_list
    @turning_off, @with_less, @waiting, @kept_doors = @deactivation.turning_off, @deactivation.with_less, @deactivation.waiting, @deactivation.kept_doors
  end

  def create
    waiting = @deactivation.waiting.size
    turned_off = @deactivation.turn_off(**agent_provenance)
    summary = summary_of(turned_off, waiting)

    respond_to do |format|
      format.html { redirect_to @return_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { turned_off: }, summary: } }
    end
  rescue Brain::Error => refusal
    respond_to do |format|
      format.html { redirect_to @return_path, status: :see_other, alert: refusal.message }
      format.json { render json: { ok: false, error: refusal.to_h }, status: refusal.status }
    end
  end

  private
    def set_deactivation
      @deactivation = Extension::Deactivation.new(params[:extension_name])
      @return_path = back_to(settings_extensions_path)
    end

    def summary_of(turned_off, waiting)
      if turned_off.any?
        titles = turned_off.map { @deactivation.title_of(it) }
        [ (turned_off.many? ? t("configurations.extensions.deactivations.create.many", titles: titles.to_sentence) : t("configurations.extensions.deactivations.create.one", title: titles.first)),
          (t("configurations.extensions.deactivations.create.waiting", count: waiting) if waiting.positive?),
          still_running(turned_off) ].compact.join(" ")
      else
        t("configurations.extensions.deactivations.create.already_off", title: @deactivation.title)
      end
    end

    # Turning memory off never stops the server that is here, which may still send what it was created to send (issue 407).
    def still_running(turned_off)
      MemorySetup.current.leaving.server if Brain::Extensions.registry.memory_providers.any? { turned_off.include?(it.extension) }
    end
end

# Remover… (P7-06e; the owner's pick B of `ext-instaladas`), over Instaladas. `new` says what leaves, what stays and what does not come back; `create` is
# his press on exactly that, which has the records exported first when he left the box marked (Extension::Removal). It is his in person and no
# command: a package's skill may be what asks an agent for it. A refusal opens the dialog again, with what is there now.
class Configurations::Extensions::RemovalsController < Configurations::BaseController
  include OverExtensions

  def new
    set_list
    @removal = Extension::Removal.new(params[:extension_name])
    @too_big = @removal.too_big.map(&:title)
  end

  def create
    @removal = Extension::Removal.new(params[:extension_name], shown: params[:shown], with_dependents: params[:with_dependents] == "1", export: params[:export_records] == "1")
    @removal.call
    redirect_to settings_extensions_path, status: :see_other, notice: done
  rescue Brain::Error => refusal
    redirect_to back, status: :see_other, alert: [ refusal.message, Extension::Records.said(@removal.exports) ].compact.join(" ")
  end

  private
    def back = Extension.exists?(name: @removal.name) ? new_settings_extension_removal_path(@removal.name) : settings_extensions_path

    def done
      titles = @removal.leaving.map(&:title)
      asides = Extension::Shelf.asides_of(Event.where(id: Current.recorded_event_ids)).map { Extension::Shelf.written(it) }
      [ t("configurations.extensions.removals.create.done", titles: Extension::Records.few(titles), count: titles.size), Extension::Records.said(@removal.exports), (t("configurations.extensions.removals.create.kept", count: @removal.count) if @removal.count.positive?),
        (t("configurations.extensions.removals.create.aside", paths: Extension::Records.few(asides, limit: 1)) if asides.any?), (t("configurations.extensions.removals.create.left", titles: Extension::Records.few(@removal.left_there.map(&:title))) if @removal.left_there.any?) ].compact.join(" ")
    end
end

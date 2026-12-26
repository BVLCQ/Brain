# Perfil › Áreas (O-01): the one place areas are added and edited, Core (N-01), so it works whichever extensions are on.
# Nova área (n) and each area's Editar open the form over the tab. An area is never removed: its slug is the code the
# processes and opportunities keep.
class Configurations::AreasController < Configurations::BaseController
  include Formable

  # The fields of an area, as the commands declare them: Brain 2's `area add` and `area update` (E-forms-map rows 56-57).
  FIELDS = {
    name: { type: :string, max: 200 },
    aliases: { type: :strings, input: :list, max_items: 50 },
    note: { type: :string, max: 2_000, input: :textarea }
  }.freeze

  command "settings.area_add", on: :create, kind: :fact, owner_word: "an area is never removed, so there is none of his to bring back", scope: :area, ui: true, irreversible: true,
    params: { name: FIELDS[:name].merge(required: true), slug: { type: :string, max: Area::SLUG_LIMIT }, aliases: FIELDS[:aliases], note: FIELDS[:note] }
      .merge(Brain::Commands::Declaration::PROVENANCE),
    example: { name: "Pós-venda", aliases: [ "encomendas" ] }
  command "settings.area_update", on: :update, kind: :fact, owner_word: :guarded, scope: :area, ui: true, inverse: "events.undo",
    params: FIELDS.merge(Brain::Commands::Declaration::PROVENANCE), example: { aliases: [ "cozinha", "forno", "fornada" ] }

  def new
    show_form new_form
  end

  def create
    given = submitted(:create)
    @area = Area.add(name: given[:name], slug: given[:slug].presence, aliases: given[:aliases] || [], note: given[:note], **provenance)

    respond_to do |format|
      format.html { redirect_to settings_profile_path(aba: "areas"), status: :see_other, notice: t("configurations.areas.create.done", name: @area.name) }
      format.json { render :show, layout: "command", status: :created, locals: { summary: t("configurations.areas.create.done", name: @area.name) } }
    end
  end

  def edit
    show_form edit_form(find_area)
  end

  def update
    area = find_area
    before = area.state
    @area = area.tap { it.revise(**submitted(:update).symbolize_keys.except(:prov, :source), **provenance) }
    summary = t(before == @area.state ? "configurations.areas.update.unchanged" : "configurations.areas.update.done", name: @area.name)

    respond_to do |format|
      format.html { redirect_to settings_profile_path(aba: "areas"), status: :see_other, notice: summary }
      format.json { render :show, layout: "command", locals: { summary: } }
    end
  end

  private
    def find_area
      Area.find_by!(slug: params[:slug])
    end

    def render_page(status)
      set_setting
      @tab = "areas"
      @profile = Profile.order(:id).first
      @areas = Area.order(:name).to_a
      render "configurations/profiles/show", status:
    end

    def new_form(values: {})
      form_for(:create, url: settings_profile_areas_path, values:, back: settings_profile_path(aba: "areas"))
    end

    def edit_form(area, values: {})
      original = { "name" => area.name, "aliases" => area.aliases, "note" => area.note }
      form_for(:update, url: settings_profile_area_path(area.slug), method: :patch, values: original.merge(values.stringify_keys), originals: original,
        changed_only: true, back: settings_profile_path(aba: "areas"), title_values: { name: area.name })
    end

    def refused_form(error)
      if action_name.in?(%w[ edit update ])
        edit_form(find_area, values: submitted(:update))
      else
        new_form(values: submitted(:create))
      end.refused(error)
    end
end

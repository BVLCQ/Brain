# A source on Fontes (G-03): Nova fonte (n) and each source's Editar open the form; its switch reads it or stops
# reading it, and Tirar takes it off the list. Every change is the present owner's (spec/07 §7).
class Configurations::SourceEntriesController < Configurations::BaseController
  include Formable

  # What is read there, in his words; its example is the kind's, from the extension that reads it. A kind that is not asked for it
  # has none, and the form then hides the field.
  def self.example_of(kind)
    I18n.t("configurations.source_entries.example", text: kind.target_hint) if Source.asks_target?(kind.key)
  end

  # A line too long is refused whole: cut by the browser, it would lose what he left out at its end (ADR-0019 item 31).
  TARGET = { type: :string, max: Source::TARGET_LIMIT, input: :text, cut: false,
    asked: ->(values) { Source.asks_target?(values["kind"] || Source.offers.first&.key) },
    placeholder: ->(values) { (values["kind"] ? Source::Kind.find(values["kind"]) : Source.offers.first)&.then { example_of(it) } } }.freeze

  command "settings.source_add", on: :create, kind: :owner_act, scope: :source, ui: true, inverse: "events.undo",
    params: {
      # The schema names no kinds: they grow with the extensions that read them, and the catalog an agent reads
      # never varies with one being on (P4-12). The form offers the kinds of the moment, each by the name its
      # extension gives it; the model refuses the rest, naming the ones there are.
      kind: { type: :string, max: 40, required: true, input: :select, choices: -> { Source.offers.map { [ it.option, it.key, { data: { example: example_of(it), example_for: "target" } } ] } } },
      target: TARGET,
      # The source's key (Brain 2's `watch` key); not `key`, which the CLI refuses as a secret's flag.
      name: { type: :string, required: true, max: 64 },
      window: { type: :string, max: 10 },
      read_tools: { type: :strings, input: :list, max_items: 50 }
    },
    example: { kind: "slack", target: "o canal dos sócios da padaria", name: "slack-padaria", window: "2d", read_tools: [ "mcp__servidor__ler_canal" ] }
  command "settings.source_update", on: :update, kind: :owner_act, scope: :source, ui: true, inverse: "events.undo",
    params: { target: TARGET, window: { type: :string, max: 10 }, read_tools: { type: :strings, input: :list, max_items: 50 }, enabled: { type: :boolean, input: :none } },
    example: { target: "o canal dos sócios da padaria", window: "3d" }
  command "settings.source_remove", on: :destroy, kind: :owner_act, ui: true, inverse: "events.undo", example: {}

  def new
    show_form new_form
  end

  def create
    given = submitted(:create)
    @source = Source.add(kind: given[:kind], key: given[:name], target: given[:target], window: given[:window], read_tools: given[:read_tools] || [])
    respond_with t("configurations.source_entries.create.done", key: @source.key), status: :created
  end

  def edit
    show_form edit_form(find_source)
  end

  def update
    source = find_source
    before = source.state
    @source = source.revise(**submitted(:update).symbolize_keys)
    respond_with t(before == @source.state ? "configurations.source_entries.update.unchanged" : "configurations.source_entries.update.done", key: @source.key)
  end

  def destroy
    @source = find_source.tap(&:remove)
    respond_with t("configurations.source_entries.destroy.done", key: @source.key)
  end

  private
    def find_source
      Source.find(params[:id])
    end

    def respond_with(summary, status: :ok)
      respond_to do |format|
        format.html { redirect_to settings_sources_path, status: :see_other, notice: summary }
        format.json { render :show, layout: "command", status:, locals: { summary: } }
      end
    end

    def render_page(status)
      set_setting
      @sources = Source.order(:kind, :key).to_a
      render "configurations/sources/show", status:
    end

    def new_form(values: {})
      form_for(:create, url: settings_source_entries_path, values: { "window" => Source::DEFAULT_WINDOW }.merge(values.stringify_keys), back: settings_sources_path)
    end

    def edit_form(source, values: {})
      original = { "target" => source.target, "window" => source.window, "read_tools" => source.read_tools }
      form_for(:update, url: settings_source_entry_path(source), method: :patch, values: original.merge("kind" => source.kind, **values.stringify_keys), originals: original,
        changed_only: true, back: settings_sources_path, title_values: { key: source.key })
    end

    # The schema refuses a line too long before the source is asked, and names a parameter: he reads the source's own words.
    def refused_form(error)
      error = Source.refusal(:revised, :target_too_long, field: :target, limit: Source::TARGET_LIMIT) if error.try(:details)&.dig(:field).to_s == "target"

      if action_name.in?(%w[ edit update ]) && (source = Source.find_by(id: params[:id]))
        edit_form(source, values: submitted(:update)).refused(error)
      elsif action_name.in?(%w[ new create ])
        new_form(values: submitted(:create)).refused(error)
      end
    end
end

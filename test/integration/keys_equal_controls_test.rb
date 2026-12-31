require "test_helper"
require "support/catalog_read"

# Every action has a key (E-02, docs/design/keyboard.md §5, test 2), asked of the markup of every page there is: RoutePages' list
# from the routes, the page with the control of each command that writes (CommandControls), and each form the browser's sweep
# leaves out. Any control that sends something counts, whether or not it says which command it is (`data-command`), and so does
# any link that opens a form or a gate, which is how most acts begin, and any button a script answers. One with no key is in the
# allowlist or in GESTURES, with its reason. A link that only goes to another page is not counted: Tab reaches it, and nothing here
# says it has no key. What a key does in the browser is KeyboardTest's.
class KeysEqualControlsTest < ActionDispatch::IntegrationTest
  include CommandControls, CatalogRead

  ALLOWLIST = Rails.root.join("test/system/keyboard_allowlist.yml")

  # The forms no command's control opens: an extension's switch, whose command's control is the card that needs no dialog, and a source's edit.
  FORMS = {
    "configurations/extensions/installations#new" => -> { new_settings_extension_installation_path(catalog_has["name"]) },
    # With no draft of that name they say so; at one, ExtensionDraftsTest and its browser's test press each key.
    "configurations/extension_drafts/publications#new" => -> { new_settings_extension_draft_publication_path("pedidos_demo") },
    "configurations/extension_drafts/removals#new" => -> { new_settings_extension_draft_removal_path("pedidos_demo") },
    "configurations/extensions/activations#new" => -> { new_settings_extension_activation_path("slack") },
    "configurations/extensions/deactivations#new" => -> { new_settings_extension_deactivation_path("processes") },
    "configurations/extensions/removals#new" => -> { new_settings_extension_removal_path(Extension.create!(name: "fornadas_demo", version: "1.0.0", kind: "declarative", source: "folder").name) },
    "configurations/source_entries#edit" => -> { edit_settings_source_entry_path(acting_as(:owner) { slack_source }) }
  }.freeze

  # What a script answers on the page itself: it sends nothing. By its Stimulus action, with why it has no key.
  GESTURES = {
    "shell-menu#open" => "the menu of a phone, which has no keys", "shell-menu#close" => "the menu of a phone, which has no keys",
    "theme#toggle" => "the look is chosen on Aparência, and Tab reaches it", "shift-hint#dismiss" => "the hint about the keys themselves: any use of Shift ends it",
    "activity#close" => "Esc", "jump#close" => "Esc", "cheatsheet#close" => "Esc", "dropdown-form#close" => "Esc",
    "toast#dismiss" => "a toast's Fechar: one per toast, over any page, so no one key; Tab reaches it",
    "activity#open" => "the header's own Atividade has `", "activity-filter#pick" => "tabs: ← and → move between them",
    "clipboard#copy" => "it copies one line beside it, and Tab reaches it",
    "combobox#pick" => "an option: ↓, ↑ and ↵ in the box", "combobox#hold" => "an option: ↓, ↑ and ↵ in the box", "combobox#remove" => "⌫ in the box takes the last one, and Tab reaches each",
    "tree-editor#add" => "one per line of the tree, and Tab reaches each", "tree-editor#remove" => "one per line of the tree, and Tab reaches each"
  }.freeze

  # Written for the people who build Brain, never the owner's.
  DEVELOPMENT = %w[ /command_probes ].freeze

  FORM = /#(new|edit|form)\z/

  # A press, and not Turbo's own `turbo:click`, which a frame hears of the links in it. A dialog is no control: it hears the clicks
  # of the ones in it, to hold back a yes given too early (dialog_controller), and each of those is counted by itself.
  ACTING = "a[href], [aria-keyshortcuts], button, input[type=submit], [data-action^='click->']:not(dialog), [data-action*=' click->']:not(dialog)".freeze

  # The markup, read once for all the tests here.
  class_attribute :read_pages

  test "gives every control a key, or a reason" do
    allowed = YAML.load_file(ALLOWLIST)
    met = Set.new
    unkeyed = controls.filter_map do |path, control|
      next if keyed?(control) || control["disabled"] || control.ancestors("form[method=dialog]").any?

      reasons = [ control["data-command"] ].compact & allowed.keys
      reasons = gestures_of(control) if reasons.empty? && !sends?(control)
      met.merge(reasons)
      "#{path}: #{control["data-command"] || control["aria-label"] || control.text.squish}" if reasons.empty? && DEVELOPMENT.exclude?(path)
    end

    assert_empty unkeyed.uniq, "a control with no key: give it one, or its data-command a reason in #{ALLOWLIST.basename}"
    assert_empty GESTURES.keys - met.to_a, "no page has these any more: take them out"
    assert_empty allowed.keys.reject { met.include?(it) || sources.match?(/["']#{it}["']/) }, "no control says it is one of these any more: take them out"
  end

  test "binds to a control the key it says it has, and no other" do
    # Esc is the open dialog's own (dialog_controller): the control that says so leaves to the page.
    keyed = controls.select { |_, control| control["aria-keyshortcuts"].present? && control["aria-keyshortcuts"] != "Escape" }
    assert_operator keyed.size, :>, 1_000

    wrong = keyed.reject { |_, control| bound(control["data-action"]) == bound(filters_of(control["aria-keyshortcuts"])) }
    assert_empty wrong.map { |path, control| "#{path}: #{control["aria-keyshortcuts"]} · #{control["data-action"]}" }.uniq
  end

  test "opens every form there is, so a new one is asked too" do
    opened = pages.keys.map { endpoint_of(it) }.to_set
    forms = RoutePages.routes.map { RoutePages.endpoint(it) }.uniq.grep(FORM)

    assert_operator forms.size, :>, 25
    assert_empty forms.reject { opened.include?(it) }, "a form no page here opens: a row in FORMS"
  end

  private
    def pages = self.class.read_pages ||= open_every_page

    def open_every_page
      @opened = {}
      CommandProbeStore.reset!
      serve_every_command
      get dev_session_path
      RoutePages.all.each { open_page(it) }
      Brain::Commands::Catalog.entries.select { it.ui == true && it.kind != "read" }.each { |entry| open_page(page_with_control(entry)) }
      FORMS.each_value { |path| open_page(instance_exec(&path)) }
      open_page("/relatorios/REL-0001") # a package's record, open among the others: `reports.comment` made it above
      @opened
    end

    def open_page(path)
      @opened[path] ||= begin
        get path
        assert_response :success, path
        css_select(ACTING).select { it.name != "a" || it["data-command"] || it["aria-keyshortcuts"] || opens_a_form?(it["href"]) }
      end
    end

    def controls = pages.flat_map { |path, found| found.map { [ path, it ] } }

    # A row's control takes the key while its row is the selected one (hotkeys_helper).
    def keyed?(control) = control["aria-keyshortcuts"].present? || control["data-row-key"].present?

    def opens_a_form?(href) = (@forms ||= {}).fetch(href) { @forms[href] = href.start_with?("/") && FORM.match?(endpoint_of(href)) }

    def sends?(control)
      control.name == "a" || control["data-command"].present? || control["type"] == "submit" || (control.name == "button" && control["type"].nil?)
    end

    def gestures_of(control)
      actions = control["data-action"].to_s.split.map { it.split("->").last }.uniq
      actions.any? && (actions - GESTURES.keys).empty? ? actions : []
    end

    # The keys a data-action or a list of filters names, whatever the control then does with one (a click or the focus).
    def bound(action) = action.to_s.split.filter_map { it[/\Akeydown\.(.+)@document->hotkey#/, 1] }.sort

    def filters_of(shortcuts)
      key, = HotkeysHelper::KEYS.find { |_, (_, said)| said == shortcuts }
      (key ? HotkeysHelper::KEYS[key].first : [ shortcuts ]).map { "keydown.#{it}@document->hotkey#click" }.join(" ")
    end

    def endpoint_of(path) = Rails.application.routes.recognize_path(path.split("?").first).values_at(:controller, :action).join("#")

    def sources = @sources ||= Dir[Rails.root.join("{app,extensions}/**/*.{erb,rb}")].map { File.read(it) }.join
end

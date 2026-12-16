require "test_helper"

# Catalog parity (F-01, M-02, spec/03 §7), as a skeleton Phase 3 grows: every command has a route, a summary, an HTML
# control (or the reason it has none) and a JSON success on the demo fixtures, and every write the owner's pages make is
# either a command or on the list of those still to become one, so a new write cannot slip in uncounted. P3-16 completes
# it; the CLI's `--dry-run` and MCP's `describe` entries join it with Phase 4.
class CatalogParityTest < ActionDispatch::IntegrationTest
  # The writes behind ApplicationController that are not commands yet: the owner's pages make them, with no JSON face.
  # Each Phase 3 task that declares one removes it here (the test below fails while it is on both), so the list only
  # shrinks.
  NOT_YET_COMMANDS = %w[
    configurations/developer_modes#create configurations/developer_modes#destroy
    configurations/extensions/activations#create configurations/extensions/deactivations#create
    configurations/uninstalls#create
    configurations/health_checks#create configurations/health_fixes#create configurations/safe_health_fixes#create
    configurations/support_bundles#create
    documents/reveals#create
  ].freeze

  # Opens the owner's session: its routes are not commands, whatever their verb.
  SIGN_IN = %w[ sessions#create dev/sessions#create ].freeze

  # A path's params, for the commands whose route names a record.
  SAMPLES = {}.freeze

  # Where the HTML face has the control that sends a command that writes: the page, and the form it posts.
  CONTROLS = { "probes.create" => "/command_probes" }.freeze

  setup { CommandProbeStore.reset! }

  test "serves every declared command with a route, under a unique name of the form area.verb" do
    assert_empty Brain::Commands::Catalog.orphans.map(&:name), "declared on an action no route serves"

    names = Brain::Commands::Catalog.entries.map(&:name)
    assert_equal names.uniq, names
    assert_operator names.size, :>=, 4
  end

  test "refuses two controllers that declare the same command name, and counts an inherited declaration once" do
    declare = ->(controller_path) { Brain::Commands::Declaration.build("probes.list", controller_path:, action: :index, kind: :read, example: {}, ui: true) }
    one = declare.("command_probes")

    assert_equal [ one ], Brain::Commands::Catalog.unique([ one, one ])
    error = assert_raises(Brain::Commands::Catalog::DuplicateName) { Brain::Commands::Catalog.unique([ one, declare.("other_probes") ]) }
    assert_includes error.message, "probes.list"
  end

  test "words every entry's reasons and summary from the locale" do
    Brain::Commands::Catalog.entries.each do |entry|
      assert I18n.exists?("commands.summaries.#{entry.name}"), "#{entry.name}: no summary"
      assert I18n.exists?("commands.irreversible.#{entry.name}"), "#{entry.name}: no reason it is irreversible" if entry.declaration.irreversible
      assert I18n.exists?("commands.no_ui.#{entry.name}"), "#{entry.name}: no reason it has no control" unless entry.declaration.ui
    end
  end

  test "counts every write behind the owner's pages as a command or as one still to be" do
    commands = Brain::Commands::Catalog.declarations.map { "#{it.controller_path}##{it.action}" }
    writes = app_routes.reject { it.verb.in?(%w[ GET HEAD ]) }.map { endpoint(it) }.uniq - SIGN_IN

    assert_empty writes - commands - NOT_YET_COMMANDS, "a write that is neither a command nor listed in NOT_YET_COMMANDS"
    assert_empty NOT_YET_COMMANDS - writes, "listed in NOT_YET_COMMANDS but not a route any more"
    assert_empty NOT_YET_COMMANDS & commands, "a command still listed in NOT_YET_COMMANDS: take it off"
  end

  test "gives every command an HTML control, or the reason it has none" do
    get dev_session_path

    Brain::Commands::Catalog.entries.each do |entry|
      next unless entry.ui == true

      if entry.declaration.read?
        get path_for(entry)
        assert_response :success, "#{entry.name} promises an HTML face"
      else
        page = CONTROLS.fetch(entry.name) { flunk "#{entry.name} promises a control: say where in CONTROLS" }
        get page
        assert_select "form[action=?][method=post]", entry.path
        assert_select "form[action=?] input[type=submit]", entry.path
      end
    end
  end

  test "succeeds on the demo fixtures with its own example, by the JSON face" do
    get dev_session_path

    Brain::Commands::Catalog.entries.each do |entry|
      path = "#{path_for(entry)}.json"

      if entry.verb == "GET"
        get path, params: entry.example
      else
        process entry.verb.downcase.to_sym, path, params: entry.example.to_json, headers: { "Content-Type" => "application/json" }
      end

      assert_response :success, "#{entry.name}: #{response.body}"
      assert_equal true, response.parsed_body["ok"], entry.name
      assert response.parsed_body["data"], entry.name
    end
  end

  private
    def path_for(entry)
      entry.path.gsub(/:(\w+)/) { SAMPLES.fetch(entry.name) { flunk "#{entry.name}'s path names :#{$1}: add a sample to SAMPLES" }.fetch($1.to_sym) }
    end

    def app_routes
      Rails.application.routes.routes.select do |route|
        route.defaults[:controller] && "#{route.defaults[:controller].camelize}Controller".safe_constantize.then { it && it < ApplicationController }
      end
    end

    def endpoint(route)
      route.defaults.values_at(:controller, :action).join("#")
    end
end

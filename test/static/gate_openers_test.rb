require "test_helper"

# `a` is Aceitar on every confirm gate (Gate::Dialog.accept_key), so it is never the key of a control that opens one.
# The page's keys are inert while a dialog is open: when Atualizar on the Servidor card was `a` and its gate's Aceitar
# is `a` too, a double-tap 120 ms apart started the memory server's update before the owner read the plan (the review
# of #203; Q-47 A). On Portas the pattern is right: `l` opens the gate and `a` accepts it. Both sides are read where
# they live, so a gate or an opener added later joins the check by itself: every gated command of the catalog with the
# route that serves it, and every `hotkey_button_to` / `hotkey_link_to` of the Core's views that names that route and
# posts with its verb.
#
# A control that carries the gate's ticket in its own press (`gate[ticket]`, Revisão's aceitar and unir) answers the
# gate as it acts, with the plan shown on the page: it opens no dialog, so it is no opener. Not read here: a submit keyed
# through `hotkey_options` inside a `form_with` (Revisão's answer and accept forms), and a ticket that is conditional
# (`if plan`): where it is absent the dialog opens on the same letter, which is Revisão's own question, not this one's.
#
# ⌘↵ cannot be kept apart like that: it sends the forms that open gates and it is a gate's too. So no key approves a dialog before it could
# be read (dialog_controller), but a form's own dialog, which asks for nothing yet. Here: every dialog of the server's is that one,
# and only the forms' says it is a form's. GateKeysTest presses them in a browser.
class GateOpenersTest < ActiveSupport::TestCase
  CALL = /hotkey_(button|link)_to\b(.*?)%>/m
  KEY = /\bkey:\s*["']?([a-z])\b/
  HELPER = /\b([a-z_]+)_path\b/
  VERB = /\bmethod:\s*:(\w+)/

  test "gives no control that opens a gate the key the gate accepts on" do
    gates = accepting_gates
    assert_includes gates.values.map(&:first), "memory.update", "the catalog no longer routes memory.update's gate by name"
    openers = views.flat_map { |path| openers_in(path, gates) }
    assert_includes openers.map { it[2] }, "memory.update",
      "no view names the route of memory.update: the check reads nothing of the gate the review of #203 found"

    clashes = openers.select { |_, _, _, key, accept| key == accept }
    assert_empty clashes.map { |path, line, command, key| "#{path}:#{line} opens #{command} on #{key}, the gate's own Aceitar" }
  end

  test "lets no key approve a dialog before it could be read, ⌘↵ included, but a form's" do
    dialog = Rails.root.join("app/views/application/_dialog.html.erb").read
    %w[ click->dialog#hold:capture turbo:morph-element->dialog#drawn keydown.meta+enter->dialog#submit ].each { assert_includes dialog, it }

    all = Dir[Rails.root.join("{app,extensions/*/app}/views/**/*.erb")].to_h { [ it.delete_prefix("#{Rails.root}/"), File.read(it) ] }
    assert_equal %w[ app/views/forms/_dialog.html.erb ], all.select { |_, text| text.include?("dialog_form_value: true") }.keys
    assert_equal %w[ app/views/application/_dialog.html.erb ], all.select { |_, text| text.include?("click->dialog#") }.keys

    drawn = all.select { |_, text| text.include?('layout: "application/dialog"') }
    assert_operator drawn.size, :>, 8
    own = drawn.select { |_, text| text[/layout: "application\/dialog".*?\bdo\b/m].match?(/\b(action|controller):/) }
    assert_equal %w[ app/views/gates/_dialog.html.erb ], own.keys, "a dialog with actions of its own loses the wait; the gate's is the styleguide's alone"

    with_dialog = all.select { |_, text| text.match?(/<dialog\b|tag\.dialog\b/) }.keys
    assert_equal %w[ app/views/application/_dialog.html.erb app/views/layouts/shell/_ask.html.erb app/views/layouts/shell/_cheatsheet.html.erb
      app/views/layouts/shell/_jump.html.erb app/views/styleguides/sections/_dialogo.html.erb ], with_dialog.sort, "a new kind of dialog: does it approve anything?"
  end

  private
    # Every gated command of the Core whose dialog accepts on a letter: `[route name, verb]` => [command, the key].
    # An extension's command is served by the catch-all route, named by nobody, so it is not read.
    def accepting_gates
      Brain::Commands::Catalog.entries.each_with_object({}) do |entry, gates|
        next if entry.declaration.controller_path == "extension_commands"
        key = Gate::Dialog.accept_key(entry.gate) or next
        route = Rails.application.routes.routes.find do |it|
          it.name && it.defaults.values_at(:controller, :action) == [ entry.declaration.controller_path, entry.declaration.action ] && it.verb.match?(entry.verb)
        end
        gates[[ route.name, entry.verb ]] = [ entry.name, key ] if route
      end
    end

    def views
      Dir[Rails.root.join("app/views/**/*.erb")].sort
    end

    # Each keyed control of the view that posts to a gated route with its verb and carries no ticket: where, the
    # command it opens, its key and the gate's.
    def openers_in(path, gates)
      text = File.read(path)
      text.to_enum(:scan, CALL).filter_map do
        kind, call = Regexp.last_match.captures
        line = text[0, Regexp.last_match.begin(0)].count("\n") + 1
        next if call.include?("gate[ticket]")

        key = call[KEY, 1] or next
        verb = (call[VERB, 1] || (kind == "button" ? "post" : "get")).upcase
        gate = call.scan(HELPER).filter_map { |name,| gates[[ name, verb ]] }.first or next

        [ path.delete_prefix("#{Rails.root}/"), line, gate.first, key, gate.last ]
      end
    end
end

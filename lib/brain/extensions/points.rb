module Brain
  module Extensions
    # The registry of points as one extension sees it: its engine's `register_points(ext)` receives one, and each call
    # registers under that extension's name, with the rules the point inherits (spec/11 §3). The points other phases
    # build (skills, doors, routines…) are open slots for now; each phase adds its rules when it lands.
    #
    # The interface's points (P2-12) take what the Core needs to place them: a locale key for each label, a template of
    # the extension's own views (`batches/pages/fornadas`), and, when the template shows data, a class of the
    # extension's own (`with:`) the Core calls for it. The Core draws the frame (the page header and its one h1, a
    # block's card and title, a tab's link) from its own components, so an extension adds only what goes inside (R10).
    class Points
      PREFIX = /\A[A-Z]{2,10}\z/
      TABLE = /\A[a-z][a-z0-9_]{0,62}\z/
      COMMAND = /\A[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+\z/
      # A key ending in `html` would print its value unescaped, so none is taken (R10).
      LOCALE_KEY = /\A[a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+(?<![._]html)\z/
      PATH = %r{\A(?:/[a-z0-9_-]+)+\z}
      # Where an action goes may name a record's code (`/fornadas/BATCH-0002`).
      ACTION_PATH = %r{\A(?:/[A-Za-z0-9_-]+(?:\.[0-9]+)*)+\z}
      TEMPLATE = %r{\A[a-z][a-z0-9_]*(?:/[a-z0-9_]+)+\z}
      FILTER = /\A[a-z][a-z0-9-]*\z/
      VERBS = %w[ get post patch put delete ].freeze
      # The areas of the Core's own commands (`health.checks`): an extension is never named like one, or its commands would
      # take a Core command's names. The parity test keeps this list equal to the Core's areas.
      CORE_COMMAND_AREAS = %w[ actions commands decisions deliveries docs doors events forms health inbox memory notes people plan probes proposals questions review
        runs settings sources ].freeze
      # The names the Core's MCP tools take beyond those areas (BrainMcp::Group, spec/03 §5): its groups (`brain_tasks`)
      # and Brain 2's read tools (`brain_query`, F-05). An extension's group is `brain_<extension>`, so none is named like
      # one. The MCP tests keep this list equal to the tools'.
      CORE_TOOL_AREAS = %w[ overview person planning portfolio project query read records search tasks timeline wins ].freeze
      # The setup wizard's own steps (spec/08 §4), each an address under /configuracao, those still to be built included: an
      # extension's step never takes one. BoardTest keeps the list equal to the spec's table.
      CORE_SETUP_STEPS = %w[ inicio voce sobre agente extensoes conectores memoria maquina app planejamento pronto ].freeze
      # Where an extension's step stands: after O que você quer usar, or as a way to begin on Boas-vindas.
      SETUP_PLACES = %i[ extensoes inicio ].freeze

      # Where a nav item sits: the numbered areas, or Mais (spec/04 §3). Both get a number key by default (O-09).
      SECTIONS = %w[ main more ].freeze

      # The Core's record pages that show tabs, by code prefix: a goal's page (pick B of `goal`). Each tabbed record page
      # the Core adds joins here.
      TABBED_RECORDS = %w[ GOAL ].freeze

      # Configurações' own address, under which every settings panel sits (spec/04 §4).
      SETTINGS_ROOT = "/configuracoes"
      CONSTANT = /\A[A-Z][A-Za-z0-9_]*(?:::[A-Z][A-Za-z0-9_]*)*\z/
      IMPORT_TYPE = /\A[a-z_]+\.[a-z_]+\z/
      # A resource's address (spec/03 §5): Brain's scheme, and nothing that could reach another one.
      URI = %r{\Abrain://[a-z0-9][a-z0-9\-/]*\z}
      # A source kind's name: a key that may hold a hyphen (`drive-doc`), as long as `sources.report` takes.
      SOURCE_KIND = /\A(?=.{1,40}\z)[a-z][a-z0-9_]*(?:-[a-z0-9_]+)*\z/

      # ADR-0003's classes, plus reads; and the gate kinds of spec/03 §1.
      KINDS = %w[ read fact autonomous owner_act door ].freeze
      GATES = %w[ none confirm exact_payload structural reason typed_consent ].freeze

      attr_reader :manifest, :root

      def initialize(registry, manifest, root: nil)
        @registry = registry
        @manifest = manifest
        @root = root
      end

      # A model and its code prefix (R13): declared in the manifest's records, and never a prefix already taken. Its table
      # is the one an isolated engine gives the model, found without loading it, which matches Active Record for
      # `Ext::Model` only; a model nested in another model, or under a module with its own `table_name_prefix`, or one that
      # keeps another table (an explicit `self.table_name`, or an STI subclass, whose rows live in its base class's)
      # declares it as `table:`. A declared table belongs to the extension: it starts with `<extension>_`.
      def record_type(name, model:, prefix:, table: nil)
        name = name.to_s
        refuse :record_undeclared, field: "records", record: name unless manifest.records.include?(name)
        refuse :prefix_invalid, field: "prefix", prefix: prefix.to_s unless prefix.is_a?(String) && PREFIX.match?(prefix)
        if (owner = @registry.prefix_owner(prefix))
          refuse :prefix_taken, field: "prefix", prefix:, owner:
        end

        unless table.nil? || (table.is_a?(String) && TABLE.match?(table) && table.start_with?("#{manifest.name}_"))
          refuse :point_invalid, field: "record_type", key: name, point: point_name(:record_type)
        end

        register :record_type, name, **{ model: model.to_s, prefix:, table: }.compact
      end

      # An action in the catalog (spec/03 §1). A command that writes declares its undo, or why it has none (R11). It is
      # named under the extension, so it never stands in for a Core command or another extension's; and a door shows
      # the owner its exact payload (R7), but for an action its manifest declares `interactive_only:`, which a ruling lets go at one press (J-08):
      # the catalog lets no extension lower a Core gate.
      #
      # With `with:` it is also served (P3-02): the Core answers `verb` at `path` (inside `/<extension>/`, a GET for a
      # read and a write otherwise), checks the token's scope, the voice, the params against `params:` and their
      # `example:` exactly as it does for its own commands, and, while the extension is on, calls the extension's class
      # with the checked params (`Handler.call(params)`, a Hash of text keys) and answers what it returns as `data`.
      # `ui:` is true when the extension's own pages have a control for it, or the locale key of the reason they have
      # none. `owner_word:` says which decision of the owner's an agent could take back by it (Commands::Declaration, D-11).
      # `attended:` refuses it to an unattended run, which its class alone would let in; `in_person:` to everyone but the owner in his session.
      # `phone:` opens a fact or an owner act to the owner at his phone, and nothing else (Brain::Commands::Declaration#phone?): true, or the
      # params he may give from there, which a command that takes `prov` or `source` lists.
      # Without `with:` the command is only registered, which is what R5 needs; it is not in the catalog.
      def command(name, summary:, kind:, gate: "none", inverse: nil, irreversible: nil, with: nil, path: nil, verb: nil, params: {}, example: nil, ui: nil, owner_word: nil, attended: false, in_person: false, phone: false)
        unless COMMAND.match?(name.to_s) && LOCALE_KEY.match?(summary.to_s) && KINDS.include?(kind) && GATES.include?(gate) &&
            (inverse.nil? || COMMAND.match?(inverse.to_s))
          refuse :command_invalid, field: "command", command: name.to_s
        end
        refuse :command_foreign, field: "command", command: name.to_s unless name.to_s.start_with?("#{manifest.name}.")
        refuse :command_area, field: "command", area: manifest.name if CORE_COMMAND_AREAS.include?(manifest.name) || CORE_TOOL_AREAS.include?(manifest.name)
        refuse :door_gate, field: "gate", command: name.to_s if kind == "door" && gate != "exact_payload" && !(gate == "none" && manifest.interactive_only?(name.to_s.delete_prefix("#{manifest.name}.")))
        refuse :command_undo, field: "inverse", command: name if kind != "read" && inverse.present? == irreversible.present?

        # What only a served command has is refused on one that is not: it would never be answered.
        refuse :command_invalid, field: "command", command: name.to_s unless with || ([ path, verb, example, ui, owner_word ].all?(&:nil?) && params.blank?)
        served = with.nil? ? {} : served_command(name, kind:, gate:, inverse:, irreversible:, summary:, with:, path:, verb:, params:, example:, ui:, owner_word:, attended:, in_person:, phone:)

        register :command, name, summary:, kind:, gate:, inverse:, irreversible:, **served
      end

      # An entry in the nav registry (lib/nav.rb): a locale key for its label, a path inside the app the Core does not
      # hold, and its section, Mais unless it is one of the numbered areas. The registry gives it its number key (O-09);
      # an extension never declares one (Q-21 D).
      def nav_item(key, label:, path:, section: "more")
        unless Manifest::KEY.match?(key.to_s) && LOCALE_KEY.match?(label.to_s) && PATH.match?(path.to_s) &&
            SECTIONS.include?(section.to_s) && Nav::CORE.none? { it.key == key.to_s }
          refuse :nav_item_invalid, field: "nav_item", key: key.to_s
        end
        refuse_core_path path

        register :nav_item, key.to_s, label:, path:, section: section.to_sym
      end

      # A page inside the shell at `path`, and its records at `path/<code>` (spec/04 §4). The Core serves it while the
      # extension is on, with the page header titled by `title`, and renders `template` with `page:`, what `with`
      # answers for the record's code, or for nil on the page itself; with no `with`, the page has no records.
      def page(key, path:, title:, template:, with: nil)
        unless Manifest::KEY.match?(key.to_s) && PATH.match?(path.to_s) && LOCALE_KEY.match?(title.to_s) &&
            own_template?(template) && (with.nil? || own_class?(with))
          refuse :point_invalid, field: "page", key: key.to_s, point: point_name(:page)
        end
        refuse_core_path path
        refuse :path_taken, field: "page", path: path.to_s if @registry.entries(:page).any? { it.attributes[:path] == path }
        refuse :path_taken, field: "page", path: path.to_s if @registry.entries(:command).any? { it.attributes[:path] == path && it.attributes[:verb] == "get" }

        register :page, key.to_s, path:, title:, template:, with: with && builder(with)
      end

      # A tab on a Core record's page, named by the record's code prefix (`GOAL`). The Core links it after its own tabs
      # and renders `template` with `code:`, the record's code, and `tab:`, what `with` answers for that code.
      def record_tab(key, on:, label:, template:, with: nil)
        unless Manifest::KEY.match?(key.to_s) && TABBED_RECORDS.include?(on.to_s) && LOCALE_KEY.match?(label.to_s) &&
            own_template?(template) && (with.nil? || own_class?(with))
          refuse :point_invalid, field: "record_tab", key: key.to_s, point: point_name(:record_tab)
        end

        register :record_tab, key.to_s, on: on.to_s, label:, template:, with: with&.to_s
      end

      # A block on Início (E-08), in the right column after the goals (pick A of `inicio`, where the prototype draws Foco
      # da semana). The Core draws its card and title and renders `template` with `block:`, what `with` answers; a
      # block whose `with` answers nil has nothing to show and stays out.
      def home_block(key, label:, template:, with: nil)
        unless Manifest::KEY.match?(key.to_s) && LOCALE_KEY.match?(label.to_s) && own_template?(template) &&
            (with.nil? || own_class?(with))
          refuse :point_invalid, field: "home_block", key: key.to_s, point: point_name(:home_block)
        end

        register :home_block, key.to_s, label:, template:, with: with&.to_s
      end

      # An action in the jump menu (⌘K, E-04): its label and where it goes. Actions come last in the one ranked list
      # (pick B of `jump`).
      def jump_action(key, label:, path:)
        unless Manifest::KEY.match?(key.to_s) && LOCALE_KEY.match?(label.to_s) && ACTION_PATH.match?(path.to_s)
          refuse :point_invalid, field: "jump_action", key: key.to_s, point: point_name(:jump_action)
        end

        register :jump_action, key.to_s, label:, path:
      end

      # A kind of item in Revisão (E-09): its label, the word that filters the queue by it (`?tipo=fornadas`), and a
      # class of the extension's own whose `call` answers its waiting items as ReviewItems, in the queue's one anatomy.
      # Its items are never batch-accepted (D-08), and a door's shows its exact payload.
      def review_item_kind(key, label:, filter:, items:)
        unless Manifest::KEY.match?(key.to_s) && LOCALE_KEY.match?(label.to_s) && FILTER.match?(filter.to_s) && own_class?(items) &&
            ::ReviewQueue::KINDS.exclude?(key.to_s) && ::ReviewQueue::FILTERS.values.exclude?(filter.to_s) &&
            @registry.entries(:review_item_kind).none? { it.attributes[:filter] == filter.to_s }
          refuse :point_invalid, field: "review_item_kind", key: key.to_s, point: point_name(:review_item_kind)
        end

        register :review_item_kind, key.to_s, label:, filter: filter.to_s, items: items.to_s
      end

      # A section of Configurações, after the Core's own (B-12), at its own address under /configuracoes. The Core draws
      # the settings menu and the page header, and renders `template` with `panel:`, what `with` answers.
      def settings_panel(key, label:, path:, template:, with: nil)
        unless Manifest::KEY.match?(key.to_s) && LOCALE_KEY.match?(label.to_s) && own_template?(template) &&
            (with.nil? || own_class?(with)) && settings_path?(path)
          refuse :point_invalid, field: "settings_panel", key: key.to_s, point: point_name(:settings_panel)
        end
        if @registry.entries(:settings_panel).any? { it.attributes[:path] == path }
          refuse :path_taken, field: "settings_panel", path: path.to_s
        end

        register :settings_panel, key.to_s, label:, path:, template:, with: with&.to_s
      end

      # A row on Saúde (B-07): its label, and a class of the extension's own whose `call` answers a HealthFinding, its
      # level and its cause in plain words (L-07).
      def health_check(key, label:, with:)
        unless Manifest::KEY.match?(key.to_s) && LOCALE_KEY.match?(label.to_s) && own_class?(with)
          refuse :point_invalid, field: "health_check", key: key.to_s, point: point_name(:health_check)
        end

        register :health_check, key.to_s, label:, with: with.to_s
      end

      # A step of the setup wizard (N-09, B-13), at `/configuracao/<key>`: its label and its template. The wizard shows the
      # steps of the extensions the owner chose, after O que você quer usar (`at: :extensoes`) and in the order they were
      # turned on. `at: :inicio` is another way to begin: a card on Boas-vindas even while the extension is off, whose
      # choice turns it on and opens its step (ADR-0031).
      def wizard_step(key, label:, template:, at: :extensoes)
        unless Manifest::KEY.match?(key.to_s) && CORE_SETUP_STEPS.exclude?(key.to_s) && LOCALE_KEY.match?(label.to_s) && own_template?(template) && SETUP_PLACES.include?(at)
          refuse :point_invalid, field: "wizard_step", key: key.to_s, point: point_name(:wizard_step)
        end

        register :wizard_step, key.to_s, label:, template:, at:
      end

      # Hears the Core's events with this action (spec/11 §5.3). The handler is a class of the extension's own, called
      # with an Event once the change commits.
      def subscribe(action, to:)
        unless Manifest::KEY.match?(action.to_s) && own_class?(to)
          refuse :subscription_invalid, field: "subscription", action: action.to_s, to: to.to_s
        end

        register :subscription, "#{action} #{to}", action: action.to_s, to: to.to_s
      end

      # This extension's implementation of the memory contract (MemoryProvider, spec/05 §4): a class of its own that
      # answers `recall`. One per extension; the loader requires the manifest to provide `memory.recall`.
      def memory_provider(key, provider:)
        unless Manifest::KEY.match?(key.to_s) && own_class?(provider) && @registry.memory_provider_of(manifest.name).nil?
          refuse :memory_provider_invalid, field: "memory_provider", key: key.to_s
        end

        register :memory_provider, key.to_s, provider: provider.to_s
      end

      # How `brain2_import` writes this extension's Brain 2 records (spec/09): a class of its own, called with the
      # ImportRecords of the Brain 2 event types it accepts. One per extension, found by the extension's name; a type may
      # be accepted by more than one extension's entry.
      def import_entry(key, to:, types:)
        unless Manifest::KEY.match?(key.to_s) && own_class?(to) && import_types?(types) && @registry.import_entry_of(manifest.name).nil?
          refuse :import_entry_invalid, field: "import_entry", key: key.to_s
        end

        register :import_entry, key.to_s, to: to.to_s, types: types.map { -it }.freeze
      end

      # A whole instance of another Brain, brought in from Brain's own page (P9-01a, spec/09 §3): a class of the extension's own that
      # answers `look(folder)`, what is there in counts, and `bring(folder, fingerprint:)`, the import; `keys(folder, hosts:)`, the
      # names of his keys there, compared with each provider's hosts, and `key_values(folder, stamp:, names:)`, what they are
      # (P9-02). The page, the owner's yes, the live job and the report are the Core's (Brain2::Import). One is offered: the first
      # registered.
      def instance_import(key, with:)
        unless Manifest::KEY.match?(key.to_s) && own_class?(with) && @registry.entries(:instance_import).none?
          refuse :point_invalid, field: "instance_import", key: key.to_s, point: point_name(:instance_import)
        end

        register :instance_import, key.to_s, with: with.to_s
      end

      # A way for the owner's phone to reach this Brain (N-14, ADR-0035): a class of the extension's own. `turn_on(port:)` sends the
      # traffic of one address to that port of this machine and answers the address (`https://…`); `turn_off` takes it back, asked
      # again too. What stops it only as it turns on is a Brain::Extensions::PhoneWayRefused. `refuses`, when it has one, answers the headers that say a request may not come in (the open internet's). `look(port:)`,
      # when it has one, answers how the way stands now, for Configurações › Celular (Phone::Look): `said`, `problem`, `accept` and `notices`,
      # all of them its own words, in a Hash. It is asked as the page is drawn and again before `turn_on`, so it writes nothing and gives up
      # in less than 5 seconds. `title`, when it has one, names its step on that page. One per extension. The Core decides who gets in, and which way is on (Phone::Way).
      def phone_way(key, with:)
        unless Manifest::KEY.match?(key.to_s) && own_class?(with) && @registry.entries(:phone_way).none? { it.extension == manifest.name }
          refuse :point_invalid, field: "phone_way", key: key.to_s, point: point_name(:phone_way)
        end

        register :phone_way, key.to_s, with: with.to_s
      end

      # A routine of the manifest's `routines`, which the Core runs (Brain::Extensions.routine): Auto-sync's step the
      # extension owns, or a Core command that runs it on demand (P4-07: git_repos' fetch). Its class, the extension's
      # own, is called with no arguments as the extension, inside `command`, one of the extension's own (R5). A routine
      # of the round names the step the owner reads in its own locale
      # (`runs.kinds.auto_sync.steps.<extension>_<key>`), checked once the app's texts are loaded (AutoSync's
      # after_initialize: at boot's first prepare they are not on yet).
      def routine(key, with:, command:)
        unless Manifest::KEY.match?(key.to_s) && own_class?(with) && COMMAND.match?(command.to_s) && command.to_s.start_with?("#{manifest.name}.") &&
            manifest.routines.any? { it["name"] == key.to_s }
          refuse :point_invalid, field: "routine", key: key.to_s, point: point_name(:routine)
        end
        register :routine, key.to_s, with: with.to_s, command: command.to_s
      end

      # The extension's skill (F-07): one Markdown file of its own — `mcp/prompts/<key>.md`, the frontmatter
      # `Brain::SkillPack` reads — is both the MCP prompt the server serves and the body the agent skill installs, so
      # the two cannot drift. Served only while the extension is on (O-05); its name is never the Core's or another
      # extension's (R13).
      def skill(key)
        key = key.to_s
        unless Manifest::KEY.match?(key) && Brain::SkillPack::NAME.match?(key)
          refuse :point_invalid, field: "skill", key:, point: point_name(:skill)
        end
        refuse :name_taken, field: "skill", key:, owner: Refused.text("extensions.core") if Brain::SkillPack.find(key)

        path = root&.join("mcp", "prompts", "#{key}.md")
        refuse :point_invalid, field: "skill", key:, point: point_name(:skill) unless path&.file?

        prompt = Brain::SkillPack.prompt(path.to_s)
        refuse :point_invalid, field: "skill", key: key.to_s, point: point_name(:skill) unless prompt.name == key.to_s

        register :skill, key.to_s, prompt: prompt
      end

      # A resource of the extension's own (spec/03 §5): an address under `brain://` the Core does not hold, its
      # description in the extension's locale, and a class of its own that answers the text, called while the
      # extension is on. The lookup is whole, so nothing of the address ever reaches a file or a query.
      def resource(key, uri:, description:, read:)
        unless Manifest::KEY.match?(key.to_s) && URI.match?(uri.to_s) && LOCALE_KEY.match?(description.to_s) && own_class?(read)
          refuse :point_invalid, field: "resource", key: key.to_s, point: point_name(:resource)
        end
        refuse :uri_taken, field: "uri", key: key.to_s, uri: uri.to_s if uri_taken?(uri.to_s)

        register :resource, key.to_s, uri: uri.to_s, description: description.to_s, read: read.to_s
      end

      # A kind on Fontes (G-03, N-02), with three keys of the extension's locale: its name, a hint of what to read in it and
      # a sample of what would arrive (the setup wizard's). `read_tools` are the tools each agent starts with, by the agent
      # (`"claude-code" => [ … ]`), judged by ReadTool: a source's own list replaces them. `write_tools` are the tools of the same
      # connector known to write, by their own names: a round that reads by it is refused each (Q-70). `on_change` says it is read when it
      # changes instead of by window (spec/07 §7), `quiet` that a read with nothing new leaves no report, so a round never
      # names it as unread, and `signal` the hard signal it feeds, one of the closed list (G-07). Its name is never
      # another extension's kind (R13): the Core has none.
      def source_kind(key, label:, target_hint:, sample:, read_tools: {}, write_tools: [], signal: nil, on_change: false, quiet: false)
        unless SOURCE_KIND.match?(key.to_s) && [ label, target_hint, sample ].all? { LOCALE_KEY.match?(it.to_s) } && tools_by_agent?(read_tools) &&
            (signal.nil? || ::Evidence::KINDS.include?(signal.to_s)) && [ on_change, quiet ].all? { it.in?([ true, false ]) }
          refuse :point_invalid, field: "source_kind", key: key.to_s, point: point_name(:source_kind)
        end
        refuse_read_tools key, read_tools
        refuse_write_tools key, write_tools

        register :source_kind, key.to_s, label: label.to_s, target_hint: target_hint.to_s, sample: sample.to_s,
          read_tools: read_tools.to_h { |agent, tools| [ agent.to_s, tools.dup.freeze ] }.freeze, write_tools: write_tools.dup.freeze,
          signal: signal&.to_s, on_change:, quiet:
      end

      # A kind of export (spec/06 §4): its label in the extension's locale and the class of its own that builds it.
      # The Core's exports (P6-03) run it, as Markdown and as HTML, wherever its kind goes. Its name is never the Core's kind.
      def export_kind(key, label:, build:)
        unless Manifest::KEY.match?(key.to_s) && LOCALE_KEY.match?(label.to_s) && own_class?(build) && !::Export::Kind::CORE.key?(key.to_s)
          refuse :point_invalid, field: "export_kind", key: key.to_s, point: point_name(:export_kind)
        end

        register :export_kind, key.to_s, label: label.to_s, build: builder(build)
      end

      # A door is declared in the manifest alone (N-07): the loader registers it from there, so an engine never
      # registers one here.
      def door(key, **)
        refuse :point_invalid, field: "door", key: key.to_s, point: point_name(:door)
      end

      (Registry::POINTS - %i[ record_type command nav_item page record_tab home_block jump_action review_item_kind
        settings_panel health_check wizard_step subscription memory_provider import_entry instance_import phone_way routine skill resource
        source_kind export_kind door ]).each do |point|
        define_method(point) { |key, **attributes| register(point, key.to_s, **attributes) }
      end

      private
        # What serving a command takes (P3-02), judged by the same Declaration the catalog builds, so a bad type, an
        # example its schema refuses or a path that is not the extension's own never registers.
        def served_command(name, with:, path:, verb:, example:, ui:, params:, owner_word:, attended:, in_person:, phone:, **declared)
          verb = (verb || (declared[:kind] == "read" ? "get" : "post")).to_s
          refuse :command_invalid, field: "command", command: name.to_s unless own_class?(with) && VERBS.include?(verb) &&
            (verb == "get") == (declared[:kind] == "read") && own_path?(path) && (ui == true || LOCALE_KEY.match?(ui.to_s))
          refuse_core_path path
          if @registry.entries(:command).any? { it.attributes[:path] == path && it.attributes[:verb] == verb } ||
              @registry.entries(:page).any? { it.attributes[:path] == path }
            refuse :path_taken, field: "command", path: path.to_s
          end

          declaration = declaration_of(name, **declared, params:, example:, ui:, owner_word:, attended:, in_person:, phone:)
          refuse :command_invalid, field: "example", command: name.to_s unless JSONSchemer.schema(declaration.schema).valid?(declaration.example)

          { with: with.to_s, path:, verb:, params:, example:, ui:, owner_word:, attended:, in_person:, phone: }
        end

        def declaration_of(name, kind:, gate:, inverse:, irreversible:, summary:, params:, example:, ui:, owner_word:, attended:, in_person:, phone:)
          Commands::Declaration.build(name, controller_path: "extension_commands", action: "call", kind:, gate:, inverse:, params:, example:,
            ui: ui == true, irreversible: irreversible.present?, owner: manifest.name, summary_key: summary, irreversible_key: irreversible.presence,
            no_ui_key: (ui unless ui == true), owner_word:, attended:, in_person:, phone:)
        rescue ArgumentError
          refuse :command_invalid, field: "command", command: name.to_s
        end

        # A served command's address is one of the extension's own: `/<extension>/…`, lowercase words.
        def own_path?(path)
          PATH.match?(path.to_s) && path.to_s.start_with?("/#{manifest.name}/")
        end

        # A class name inside the extension's own namespace, never the Core's or another extension's.
        def own_class?(name)
          CONSTANT.match?(name.to_s) && name.to_s.start_with?("#{namespace}::")
        end

        # What makes a kind's document, or answers a page: the class by its name, so a reload finds the new one.
        def builder(build) = build.to_s

        def namespace
          manifest.name.camelize
        end

        # A template of the extension's own views, under its own folder.
        def own_template?(template)
          TEMPLATE.match?(template.to_s) && template.to_s.start_with?("#{manifest.name}/")
        end

        # One section's address right under /configuracoes, none of the Core's own.
        def settings_path?(path)
          PATH.match?(path.to_s) && path.to_s.start_with?("#{SETTINGS_ROOT}/") && path.to_s.count("/") == 2 &&
            [ *Nav::SETTINGS.map(&:path), *Nav::PLANNED_SETTINGS, Nav::NEWS_PATH ].exclude?(path.to_s)
        end

        # A page or a nav item never takes an address the Core serves: an area of the nav registry, its records, or the
        # Core's other pages (Nav.core_path?).
        def refuse_core_path(path)
          refuse :path_taken, field: "path", path: path.to_s if Nav.core_path?(path.to_s)
        end

        def point_name(point)
          Refused.text("extensions.points.#{point}")
        end

        def import_types?(types)
          types.is_a?(Array) && types.any? && types.all? { it.is_a?(String) && IMPORT_TYPE.match?(it) } && types.uniq.size == types.size
        end

        def tools_by_agent?(tools)
          tools.is_a?(Hash) && tools.values.all? { it.is_a?(Array) && it.uniq.size == it.size }
        end

        def refuse_read_tools(key, tools)
          tools.each do |agent, names|
            refuse :read_tool_agent, field: "read_tools", key: key.to_s, agent: agent.to_s unless ::Harness::Agent[agent]

            names.each do |name|
              if (reason = ReadTool.refusal(name))
                refuse reason, field: "read_tools", key: key.to_s, tool: name.to_s
              end
            end
          end
        end

        # Each by its own name, with no server: a round refuses it on any (Harness::Restriction).
        def refuse_write_tools(key, names)
          refuse :point_invalid, field: "source_kind", key: key.to_s, point: point_name(:source_kind) unless names.is_a?(Array) && names.uniq.size == names.size

          names.each do |name|
            refuse :write_tool_invalid, field: "write_tools", key: key.to_s, tool: name.to_s unless ReadTool.writes?(name)
          end
        end

        # The Core's own addresses, and another extension's: whoever registered first holds the URI (R13). The Core's
        # list is held once, where its table builds it from (Resources::CORE_URIS).
        def uri_taken?(uri)
          BrainMcp::Resources::CORE_URIS.include?(uri) || @registry.entries(:resource).any? { it.attributes[:uri] == uri }
        end

        def register(point, key, **attributes)
          @registry.register(point, extension: manifest.name, key:, **attributes)
        end

        def refuse(reason, field:, **values)
          raise Refused.new(reason, field:, extension: manifest.name, **values)
        end
    end
  end
end

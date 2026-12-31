module Brain
  module Extensions
    # An extension's extension.yml (spec/11 §4), read strictly: a key it does not know, or a value of the wrong shape,
    # refuses the extension, so the manifest never says less than the extension does. Version ranges are only checked
    # for their syntax here; the Resolver decides whether they can be met.
    class Manifest
      NAME = /\A[a-z][a-z0-9_]{1,39}\z/
      VERSION = /\A[0-9]+\.[0-9]+\.[0-9]+\z/
      KEY = /\A[a-z][a-z0-9_]*\z/
      CAPABILITY = /\A[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+\z/
      LABEL = /[a-z0-9](?:[a-z0-9-]*[a-z0-9])?/
      # A host on the internet, by its name: no address in numbers, whatever their base, no name of this machine or of his own
      # network, and none in the coded form of another alphabet (`xn--`), which nobody can read before saying yes to it (R4).
      HOST = /\A(?=.{1,253}\z)(?!.*(?:\A|\.)xn--)(?:#{LABEL.source}\.)+(?!(?:local|localhost|localdomain|internal|intranet|lan|home|corp|arpa)\z)[a-z]{2,63}\z/
      # Where Configurações › Extensões files an extension (the owner's pick B of `ext-instaladas`, cards by category);
      # one that names none is filed under the last, `other`.
      CATEGORIES = %w[ memory sources portfolio calendar reports operations install other ].freeze

      # Every run of an extension's door is approved item by item on its exact payload (O-07, R7, ADR-0003).
      APPROVAL = "per_item_exact_payload"
      # Where a door runs (spec/06 §2): through the agent — which declares at least the tool it may use (ADR-0007:
      # the owner keeps the tool list for each door) — or on this machine, which carries none. `tools_from:` and `undo:`
      # land with the door runner that runs them (P6-01).
      DOOR_FIELDS = %w[ via tools approval unattended interactive_only ].freeze
      VIA = %w[ agent local ].freeze
      # A connector tool's name is the agent's own (ADR-0007 §4, P0-07 §2): the `google` doors declare
      # `mcp__claude_ai_Google_Calendar__create_event`, capitals included — a shape one of Brain's tools never has,
      # and `BRAIN_TOOL` still refuses those by their own shape. A space is still no name.
      TOOL = /\A[A-Za-z][A-Za-z0-9_-]{0,63}\z/
      # A door's tools are the connector's (ADR-0007): never one of Brain's own MCP tools — by this Brain's server's
      # names (`mcp__brain3__*`, and `mcp__brain__*` after the switch), or by the `brain_*` shape another server serves them under (Brain 2's read tools).
      # The match is case-insensitive: the connector's names carry capitals, and a capital changes no letter of the
      # name Brain refuses (`MCP__brain3__brain_tasks` is the same tool as its lowercase spelling).
      # The door run's config registers Brain's own MCP server, so a declaration that named one would resolve in the
      # run and hand an unattended agent Brain's tools.
      BRAIN_TOOL = /\Amcp__(?:(?:#{ServerName::NAMES.join("|")})__|[a-z0-9_-]+__brain_)/i
      # Where a routine runs: Auto-sync's round (spec/07 §5), after its step 3, in dependency order. A routine with
      # no `in` runs only when something asks for it (P4-07: `brain_sources.repos_fetch`). A routine's own schedule
      # lands when the first routine needs one.
      ROUTINE_FIELDS = %w[ name in ].freeze
      ROUTINE_INS = %w[ auto_sync ].freeze

      # One yes, given on the door's page, that stays (Doors::Folder::StandingYes).
      ON_ENABLE = "on_enable"

      # The standing approvals a ruling names, by extension and door, each action with its mode (R7): J-05 and spec/06
      # door 6 approve the Drive folders' sync once, when the door is switched on. No other door may declare one, and no
      # manifest that does not come from `extensions/` (an `official` one) is granted one, whatever its name.
      STANDING_APPROVALS = { [ "opportunity_drive", "opportunity_drive" ] => { "sync" => ON_ENABLE } }.freeze

      # What a ruling lets a door do with nobody present, by extension and door (D-10, ADR-0003 Amendment): P-11 alone, which takes the future
      # focus blocks of closed tasks out of the owner's calendar. The list is closed, as the one above is, and for the same manifests.
      UNATTENDED = { [ "focus", "focus" ] => %w[ remove_closed ] }.freeze

      # What a ruling lets a door do at one press of his, with no gate of its own, by extension and door (J-08): the new name of what Brain named, after the title
      # changed, and the way back. Never with nobody present. The list is closed as the ones above are, and for the same manifests.
      INTERACTIVE_ONLY = { [ "opportunity_drive", "opportunity_drive" ] => %w[ rename rename_back ] }.freeze

      FIELDS = %w[ name version requires_brain title summary category requires enhances requires_capability capabilities
        exports reads records doors routines egress credential outbound ].freeze

      attr_reader(*FIELDS)

      class << self
        def load(path, official = false)
          parse_yaml(File.read(path), official)
        end

        def parse_yaml(text, official = false)
          parse(YAML.safe_load(text, aliases: false), official)
        rescue Psych::Exception => error
          raise Refused.new(:manifest_unreadable, reason: error.class.name.demodulize)
        end

        # `official` is positional: callers hand the document as bare `"name" => …` pairs, which a keyword would swallow.
        def parse(document, official = false)
          new(document, official:)
        end
      end

      # Whether it ships with Brain (Loader): said by where it was read from, never by itself.
      def official? = @official

      def initialize(document, official: false)
        raise Refused.new(:manifest_not_mapping) unless document.is_a?(Hash)

        @document = document
        # Only `true` is official: a hash a caller meant as a keyword (`official: false`) must not grant the approval.
        @official = official == true
        if (unknown = (document.keys - FIELDS).first)
          refuse(unknown.to_s)
        end

        @name = read("name") { it.is_a?(String) && NAME.match?(it) }
        @version = read("version") { it.is_a?(String) && VERSION.match?(it) }
        @requires_brain = read("requires_brain") { range?(it) }
        @title = read("title", nil) { it.nil? || it.is_a?(String) }
        @summary = read("summary", nil) { it.nil? || (it.is_a?(String) && OneLine.of?(it)) }
        @category = read("category", "other") { CATEGORIES.include?(it) }
        @requires = read("requires", {}) { dependencies?(it) }
        @enhances = read("enhances", {}) { dependencies?(it) }
        @requires_capability = read("requires_capability", []) { list_of?(it, CAPABILITY) }
        @capabilities = read("capabilities", []) { list_of?(it, CAPABILITY) }
        @exports = read("exports", {}) { it.is_a?(Hash) }
        @reads = read("reads", []) { it.is_a?(Array) && it.all?(String) }
        @records = read("records", []) { list_of?(it, KEY) && it.uniq.size == it.size }
        @doors = read("doors", {}) { doors?(it) }
        @routines = read("routines", []) { routines?(it) }
        @egress = read("egress", []) { list_of?(it, HOST) && it.uniq.size == it.size }
        @credential = read("credential", nil) { it.nil? || egress.include?(it) }
        @outbound = read("outbound", []) { outbound_purposes?(it) }

        freeze
      end

      # The purposes it may call out for: those of the Core's it lists, and its own when it declares a host.
      def purposes = egress.any? ? outbound | [ own_purpose ] : outbound
      def own_purpose = "extension.#{name}"
      # Whether a door of it does this at one press of his, with no gate of its own (INTERACTIVE_ONLY).
      def interactive_only?(action) = doors.values.any? { it["interactive_only"].to_a.include?(action) }

      private
        def read(field, default = :required)
          value = @document.fetch(field) { default == :required ? nil : default }
          yield(value) ? value.freeze : refuse(field)
        end

        def refuse(field)
          why = FIELDS.include?(field) ? Refused.text("extensions.refusals.manifest_why.#{field}", known: CATEGORIES.join(", ")) : Refused.text("extensions.refusals.manifest_why.unknown", known: FIELDS.join(", "))
          raise Refused.new(:manifest_invalid, field:, extension: @document["name"].to_s.presence || "?", why:)
        end

        def range?(value)
          value.is_a?(String) && value.present? && Gem::Requirement.new(*value.split)
        rescue Gem::Requirement::BadRequirementError
          false
        end

        def dependencies?(value)
          value.is_a?(Hash) && value.all? { |name, range| NAME.match?(name.to_s) && range?(range) }
        end

        def list_of?(value, pattern)
          value.is_a?(Array) && value.all? { it.is_a?(String) && pattern.match?(it) }
        end

        # Each door a mapping with where it runs, the tools its agent may use, and its approval: every action it runs,
        # each approved item by item on its exact payload, or by the standing approval a ruling names for it. A door
        # through the agent declares at least one tool (ADR-0007); one that runs here declares none. A field it does
        # not know refuses the manifest: it would say more than the Core runs.
        def doors?(value)
          value.is_a?(Hash) && value.all? do |door, fields|
            KEY.match?(door.to_s) && fields.is_a?(Hash) && approval?(door.to_s, fields["approval"]) &&
              fields.keys.all? { |field| DOOR_FIELDS.include?(field.to_s) } && via?(fields) && tools?(fields) &&
              named?(UNATTENDED, door.to_s, fields.fetch("unattended", [])) &&
              named?(INTERACTIVE_ONLY, door.to_s, fields.fetch("interactive_only", [])) && (fields["interactive_only"].to_a & fields["approval"].keys).empty?
          end
        end

        def via?(fields)
          VIA.include?(fields.fetch("via", "agent"))
        end

        def tools?(fields)
          tools = fields["tools"]
          if fields.fetch("via", "agent") == "agent"
            tools.is_a?(Array) && tools.any? && tools.all? { |tool| door_tool?(tool) } && tools.uniq.size == tools.size
          else
            tools.nil?
          end
        end

        # One of a door's tools: a connector tool's name — never one of Brain's own, which fails the manifest at
        # load, naming the tool (the door run's own config registers Brain's server, so the name would resolve there).
        def door_tool?(tool)
          return false unless tool.is_a?(String) && TOOL.match?(tool)
          raise Refused.new(:door_tool_brain, field: "doors", extension: @document["name"].to_s.presence || "?", tool:) if BRAIN_TOOL.match?(tool)

          true
        end

        def approval?(door, approval)
          standing = @official ? STANDING_APPROVALS.fetch([ @document["name"], door ], {}) : {}

          approval.is_a?(Hash) && approval.any? &&
            approval.all? { |action, mode| KEY.match?(action.to_s) && [ APPROVAL, standing[action.to_s] ].compact.include?(mode) }
        end

        # Whether a ruling names each of these actions of the door in its closed list.
        def named?(rulings, door, actions)
          allowed = @official ? rulings.fetch([ @document["name"], door ], []) : []
          actions.is_a?(Array) && (actions - allowed).empty? && actions.uniq.size == actions.size
        end

        # Each routine its name, and where it runs when it says: a name is declared once.
        def routines?(value)
          value.is_a?(Array) && value.all? do |routine|
            routine.is_a?(Hash) && KEY.match?(routine["name"].to_s) && routine.keys.all? { |field| ROUTINE_FIELDS.include?(field.to_s) } &&
              (routine["in"].nil? || ROUTINE_INS.include?(routine["in"]))
          end && value.map { it["name"] }.uniq.size == value.size
        end

        # An extension's purpose (`extension.<name>`) is its own alone.
        def own_purpose?(purpose) = !::Outbound::EXTENSION_PURPOSE.match?(purpose) || purpose == "extension.#{@document["name"]}"

        # The Outbound purposes the extension may call through Brain::Extensions.request, each on Outbound's closed list. Those Brain
        # brings extensions in by are its own: one could go to a host nobody showed him, with his press on another thing.
        def outbound_purposes?(value)
          value.is_a?(Array) && value.all? { it.is_a?(String) && ::Outbound.purpose?(it) && !it.start_with?("extensions.") && own_purpose?(it) } && value.uniq.size == value.size
        end
    end
  end
end

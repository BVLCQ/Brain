require "mcp"

module BrainMcp
  # A tool group (F-03, spec/03 §5): the catalog's commands of one area, as one MCP tool that takes `{action, params}`.
  # `describe` returns the actions the caller may call, each with its catalog entry (the same schema `/commands.json`
  # serves), and any other action is dispatched as an internal request to the command's own controller action with the
  # caller's token (ADR-0002), so the scope, the voice, the schema, the events and the refusals are the JSON face's.
  #
  # The groups are built from the catalog on every request, so they cannot drift from it. Each Core area maps to its
  # group by name below; extensions' groups are P4-12's.
  class Group
    class Unmapped < StandardError; end
    class Collision < StandardError; end

    # The Core's command areas, by the tool that serves them. The spec's table names `brain_tasks`, `brain_planning` and
    # `brain_records`; an area of its own keeps its name. A new Core area is added here, or /mcp refuses to start.
    TOOLS = {
      "actions" => "brain_tasks", "plan" => "brain_planning", "deliveries" => "brain_records", "decisions" => "brain_records",
      "notes" => "brain_records", "people" => "brain_people",
      # The portfolio's links (K-02, P3-11c): the spec's brain_portfolio takes doc_link (spec/03 §5).
      "docs" => "brain_portfolio",
      "health" => "brain_health", "events" => "brain_events", "forms" => "brain_forms", "commands" => "brain_commands",
      "probes" => "brain_probes", "runs" => "brain_runs", "settings" => "brain_settings", "memory" => "brain_memory",
      "inbox" => "brain_inbox", "sources" => "brain_sources", "doors" => "brain_doors",
      # Revisão's (P3-08): the spec's `brain_review` takes the proposals', the questions' and the batch's commands.
      "proposals" => "brain_review", "questions" => "brain_review", "review" => "brain_review"
    }.freeze

    # Brain 2's read tools keep their names (F-05, P4-04), so no group takes one.
    READ_TOOLS = %w[
      brain_overview brain_search brain_project brain_person brain_decisions brain_actions brain_timeline brain_wins
      portfolio_overview process opportunity opportunities brain_read brain_query
    ].freeze

    DESCRIBE = "describe"

    class << self
      # Every group of the moment: the Core's, by its area's tool, and, while an extension is on (O-05), one
      # `brain_<extension>` with its served commands (P4-12). The name is the extension's alone to take: the loader
      # refuses one named like a Core area or a read tool (R13), and the constructor refuses one of Brain 2's tools.
      def all
        core = Brain::Commands::Catalog.entries.select { it.owner == "core" }
        groups = core.group_by { tool_for(it) }.map { |name, list| new(name, list) }
        extension_groups(groups)
      end

      # The tools a call sees: `tools/list` shows the groups with an action the caller may call, with only those actions;
      # `tools/call` resolves against every group, so an action the caller may not call reaches the command layer and is
      # refused there, as the JSON face refuses it.
      def tools_for(access, calling: false)
        return [] unless access

        groups = all
        groups = groups.select { it.visible(access).any? } unless calling
        groups.map { it.tool(access) }
      end

      private
        def tool_for(entry)
          area = entry.name.split(".").first
          TOOLS.fetch(area) { raise Unmapped, "#{entry.name}: the area #{area} has no MCP group in BrainMcp::Group::TOOLS" }
        end

        # The extensions' groups, each named after its extension, in the order the extensions were turned on and, within
        # one, the commands' own order. An extension with no served command has no group to show.
        def extension_groups(groups)
          Brain::Extensions.slots(:command).select { it.attributes[:with] }
            .group_by(&:extension)
            .each do |extension, commands|
              groups << new("brain_#{extension}", commands.map { Brain::Commands::Catalog.entry_of(ExtensionCommand.new(it)) })
            end
          groups.sort_by(&:name)
        end
    end

    # A call whose text is no UTF-8 is refused in words: the JSON it came in reads, and nothing after it does.
    def self.refuse_unreadable(arguments)
      JSON.generate(arguments)
    rescue JSON::GeneratorError
      raise Brain::Error::Usage.new(I18n.t("brain.errors.json_malformed"))
    end

    attr_reader :name, :actions

    def initialize(name, entries)
      raise Collision, "#{name} is one of Brain 2's read tools (F-05)" if READ_TOOLS.include?(name)

      @name = name
      @actions = entries.each_with_object({}) do |entry, actions|
        action = entry.name.split(".", 2).last.tr(".", "_")
        raise Collision, "#{name}: #{entry.name} takes the action #{action}, which is taken" if action == DESCRIBE || actions.key?(action)

        actions[action] = entry
      end.freeze
    end

    # The actions the caller may call, by name.
    def visible(access)
      actions.select { |_, entry| access.sees?(entry) }
    end

    # The MCP tool the caller sees: its actions in the schema and the description, `quote` for a relay token that may
    # write, and the hints of what the visible actions do.
    def tool(access)
      group = self
      shown = visible(access)
      read_only = shown.values.all? { it.declaration.read? }

      MCP::Tool.define(name:, description: description(shown), input_schema: input_schema(access, shown, read_only),
        annotations: { read_only_hint: read_only, destructive_hint: !read_only, idempotent_hint: read_only, open_world_hint: false }) do |server_context:, **arguments|
        group.call(Access.from(server_context.auth_info), arguments)
      end
    end

    # One call: `describe`, or a command dispatched to its controller action. The answer is the command layer's envelope,
    # as JSON text that is safe on a terminal; a refusal is a tool error.
    def call(access, arguments)
      action, params, quote = parse(arguments)
      body = action == DESCRIBE ? describe(access) : dispatch(access, action, params, quote)

      respond body
    rescue Brain::Error => error
      respond({ "ok" => false, "error" => error.to_h.stringify_keys })
    end

    def describe(access)
      shown = visible(access).map { |action, entry| { "action" => action, **entry.as_json, "path_params" => entry.path_params } }

      { "ok" => true, "data" => { "tool" => name, "actions" => shown }, "summary" => I18n.t("mcp.describe.summary", tool: name, count: shown.size) }
    end

    private
      def description(shown)
        lines = shown.map { |action, entry| I18n.t("mcp.group.action", action:, summary: entry.summary) }
        [ I18n.t("mcp.group.description", tool: name), *lines ].join("\n")
      end

      def input_schema(access, shown, read_only)
        properties = {
          action: { type: "string", enum: [ DESCRIBE, *shown.keys ], description: I18n.t("mcp.group.schema.action") },
          params: { type: "object", description: I18n.t("mcp.group.schema.params") }
        }
        if access.relay? && !read_only
          properties[:quote] = { type: "string", maxLength: Brain::Commands::Declaration::MAX_LENGTH, description: I18n.t("mcp.group.schema.quote") }
        end

        # No `required`: a call without an action is refused by `parse`, in the command layer's words, not the gem's.
        { properties:, additionalProperties: false }
      end

      # The arguments the gem hands in (symbol keys, all the way down): `action`, `params` and, for a relay, `quote`. The
      # params are judged by the command itself, so here only their shape is.
      def parse(arguments)
        self.class.refuse_unreadable(arguments)
        extra = arguments.keys.map(&:to_s) - %w[ action params quote ]
        raise Brain::Error::Usage.new(I18n.t("brain.errors.param_unknown", field: extra.first), field: extra.first) if extra.any?

        action, params, quote = arguments.values_at(:action, :params, :quote)
        raise Brain::Error::Usage.new(I18n.t("mcp.errors.action_text"), field: "action") unless action.is_a?(String)
        raise Brain::Error::Usage.new(I18n.t("brain.errors.params_object"), field: "params") unless params.nil? || params.is_a?(Hash)

        [ action, params.to_h.deep_stringify_keys, quote ]
      end

      def dispatch(access, action, params, quote)
        entry = actions[action] or raise Brain::Error::NotFound, I18n.t("mcp.errors.action_unknown", tool: name, action: action.truncate(64))
        path = entry.json_path(params)
        rest = params.except(*entry.path_params)
        rest = quoted(rest, quote) unless quote.nil?

        InternalDispatch.call(method: entry.verb, path:, token: access.token, params: rest)[:body]
      end

      # The owner's words travel in the body beside the params, as the JSON face takes them (D-06).
      def quoted(params, quote)
        if params.key?("quote") && params["quote"] != quote
          raise Brain::Error::Usage.new(I18n.t("mcp.errors.quote_twice"), field: "quote")
        end

        params.merge("quote" => quote)
      end

      def respond(body)
        MCP::Tool::Response.new([ { type: "text", text: Brain::SafeJson.generate(body) } ], error: body["ok"] != true)
      end
  end
end

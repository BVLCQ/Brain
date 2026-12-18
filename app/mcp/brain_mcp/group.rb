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
      "health" => "brain_health", "events" => "brain_events", "forms" => "brain_forms", "commands" => "brain_commands",
      "probes" => "brain_probes", "runs" => "brain_runs", "settings" => "brain_settings", "memory" => "brain_memory",
      "inbox" => "brain_inbox",
      # Revisão's (P3-08): the spec's `brain_review` takes the proposals', the questions' and the batch's commands.
      "proposals" => "brain_review", "questions" => "brain_review", "review" => "brain_review"
    }.freeze

    # Brain 2's read tools keep their names (F-05, P4-04), so no group takes one.
    READ_TOOLS = %w[
      brain_overview brain_search brain_project brain_person brain_decisions brain_actions brain_timeline brain_wins
      portfolio_overview process opportunity opportunities brain_read brain_query
    ].freeze

    DESCRIBE = "describe"

    # A record's code or id in a path (`TASK-0902`, `PROJ-91`, an event's number): nothing that could reach another path.
    SEGMENT = /\A[A-Za-z0-9](?:[A-Za-z0-9_-]|\.(?!\.)){0,99}\z/

    class << self
      # Every group of the Core's commands, by name.
      def all
        entries = Brain::Commands::Catalog.entries.select { it.owner == "core" }
        entries.group_by { tool_for(it) }.map { |name, list| new(name, list) }.sort_by(&:name)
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
      shown = visible(access).map { |action, entry| { "action" => action, **entry.as_json, "path_params" => path_params(entry) } }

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
        extra = arguments.keys.map(&:to_s) - %w[ action params quote ]
        raise Brain::Error::Usage.new(I18n.t("brain.errors.param_unknown", field: extra.first), field: extra.first) if extra.any?

        action, params, quote = arguments.values_at(:action, :params, :quote)
        raise Brain::Error::Usage.new(I18n.t("mcp.errors.action_text"), field: "action") unless action.is_a?(String)
        raise Brain::Error::Usage.new(I18n.t("brain.errors.params_object"), field: "params") unless params.nil? || params.is_a?(Hash)

        [ action, params.to_h.deep_stringify_keys, quote ]
      end

      def dispatch(access, action, params, quote)
        entry = actions[action] or raise Brain::Error::NotFound, I18n.t("mcp.errors.action_unknown", tool: name, action: action.truncate(64))
        path = route(entry, params)
        rest = params.except(*path_params(entry))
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

      # The command's path with its record filled in, checked to reach the command's own controller action: a code that
      # tried to reach another path is refused before anything is dispatched.
      def route(entry, params)
        path = entry.path.gsub(/:(\w+)/) { segment(params, $1) } + ".json"
        routed = Rails.application.routes.recognize_path(path, method: entry.verb)

        if routed.values_at(:controller, :action, :format) == [ entry.declaration.controller_path, entry.declaration.action, "json" ] &&
            path_params(entry).all? { routed[it.to_sym].to_s == params[it].to_s }
          path
        else
          raise Brain::Error::NotFound
        end
      rescue ActionController::RoutingError
        raise Brain::Error::NotFound
      end

      def segment(params, field)
        raise Brain::Error::Usage.new(I18n.t("brain.errors.param_missing", field:), field:) unless params.key?(field)

        value = params[field]
        unless (value.is_a?(String) || value.is_a?(Integer)) && SEGMENT.match?(value.to_s)
          raise Brain::Error::Usage.new(I18n.t("mcp.errors.path_param", field:), field:)
        end

        value.to_s
      end

      def path_params(entry)
        entry.path.scan(/:(\w+)/).flatten
      end

      def respond(body)
        MCP::Tool::Response.new([ { type: "text", text: Brain::SafeJson.generate(body) } ], error: body["ok"] != true)
      end
  end
end

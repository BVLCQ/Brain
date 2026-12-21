module BrainMcp
  # `brain://contract` (spec/03 §5, F-07): what an agent reads to use Brain, written from the server's instructions and
  # the catalog each time it is read, never by hand, so it cannot drift from either. Each Core group, and each of its
  # actions with its summary, the scope it needs, its class, its gate, who may call it and its params; then Brain 2's
  # read tools (BrainMcp::ReadTools), with their words and their params. The Core's alone, as the catalog's snapshot is,
  # so the text does not depend on which extensions the machine has on (their groups are P4-12's).
  #
  # Snapshotted in `test/snapshots/mcp_resource_contract.md`; `bin/rails mcp:snapshot` rewrites it.
  module Contract
    URI = "brain://contract"
    SNAPSHOT = "test/snapshots/mcp_resource_contract.md"
    VOICES = %w[ owner relay agent unattended ].freeze

    module_function

    def markdown
      lines = [ "# #{t("title")}", "", Endpoint.instructions, "", "## #{t("calling.title")}", "", t("calling.body"), "",
        "## #{t("read_tools.title")}", "", t("read_tools.body"), "" ]
      ReadTools::DEFINITIONS.each { |definition| lines.concat(read_tool_lines(definition)) }

      Group.all.each do |group|
        lines << "## #{group.name}" << ""
        group.actions.each { |action, entry| lines.concat(action_lines(group, action, entry)) }
      end

      lines.join("\n").rstrip + "\n"
    end

    def action_lines(group, action, entry)
      declaration = entry.declaration
      facts = [ t("scope", needed: declaration.required_scope), t("kinds.#{entry.kind}"), t("gates.#{entry.gate}") ]

      [ "### `#{group.name}.#{action}`", "", entry.summary, "",
        "- #{facts.join(" · ")}",
        "- #{t("presence_label")}: #{VOICES.map { "#{t("voices.#{it}")} #{t("presence.#{entry.presence.fetch(it)}")}" }.join("; ")}",
        "- #{t("params_label")}: #{params(entry.path.scan(/:(\w+)/).flatten, entry.schema.fetch("properties", {}), Array(entry.schema["required"]))}", "" ]
    end

    # Brain 2's read tools, each with Brain 2's words and its params: a read every presence may make.
    def read_tool_lines(definition)
      [ "### `#{definition.name}`", "", ReadTools.description(definition), "",
        "- #{[ t("scope", needed: "read"), t("kinds.read") ].join(" · ")}",
        "- #{t("params_label")}: #{params([], ReadTools.input_schema(definition)[:properties], definition.required)}", "" ]
    end

    def params(path_params, properties, required)
      described = path_params.map { "`#{it}` (#{t("path_param")})" }
      described += properties.map do |name, spec|
        type = spec["enum"] ? spec["enum"].join(" | ") : t("types.#{spec["type"]}", default: spec["type"].to_s)
        "`#{name}` (#{[ type, (t("required") if required.include?(name)) ].compact.join(", ")})"
      end

      described.empty? ? t("no_params") : described.join(", ")
    end

    def t(key, **options)
      I18n.t(key, scope: "mcp.contract", **options)
    end
  end
end

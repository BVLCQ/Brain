module BrainMcp
  # `brain://contract` (spec/03 §5, F-07): what an agent reads to use Brain, written from the server's instructions and
  # the catalog each time it is read, never by hand, so it cannot drift from either. Each Core group, and each of its
  # actions with its summary, the scope it needs, its class, its gate, who may call it and its params. The Core's alone,
  # as the catalog's snapshot is, so the text does not depend on which extensions the machine has on (their groups are
  # P4-12's).
  #
  # Snapshotted in `test/snapshots/mcp_resource_contract.md`; `bin/rails mcp:snapshot` rewrites it.
  module Contract
    URI = "brain://contract"
    SNAPSHOT = "test/snapshots/mcp_resource_contract.md"
    VOICES = %w[ owner relay agent unattended ].freeze

    module_function

    def markdown
      lines = [ "# #{t("title")}", "", Endpoint.instructions, "", "## #{t("calling.title")}", "", t("calling.body"), "" ]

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
        "- #{t("params_label")}: #{params(entry)}", "" ]
    end

    def params(entry)
      properties = entry.schema.fetch("properties", {})
      required = Array(entry.schema["required"])
      described = entry.path.scan(/:(\w+)/).flatten.map { "`#{it}` (#{t("path_param")})" }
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

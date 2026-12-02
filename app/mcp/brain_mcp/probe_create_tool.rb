require "json"
require "mcp"

module BrainMcp
  class ProbeCreateTool < MCP::Tool
    tool_name "brain_probe_create"
    description "Registra um novo item na sonda de comandos do Brain (requer escopo write)."
    annotations(
      read_only_hint: false,
      destructive_hint: false,
      idempotent_hint: false,
      open_world_hint: false
    )
    input_schema(
      properties: {
        title: { type: "string", description: "Título curto do item" },
        note: { type: "string", description: "Observação opcional" }
      },
      required: [ "title" ],
      additionalProperties: false
    )

    class << self
      def call(title:, note: nil, server_context:)
        result = InternalDispatch.call(
          method: :post,
          path: "/command_probes.json",
          token: server_context.auth_info.token,
          params: { command_probe: { title: title, note: note }.compact }
        )
        MCP::Tool::Response.new(
          [ { type: "text", text: JSON.generate(result[:body]) } ],
          error: result[:status] >= 400
        )
      end
    end
  end
end

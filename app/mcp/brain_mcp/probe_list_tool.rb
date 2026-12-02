require "json"
require "mcp"

module BrainMcp
  class ProbeListTool < MCP::Tool
    tool_name "brain_probe_list"
    description "Lista os itens registrados na sonda de comandos do Brain (somente leitura)."
    annotations(
      read_only_hint: true,
      destructive_hint: false,
      idempotent_hint: true,
      open_world_hint: false
    )
    input_schema(properties: {}, additionalProperties: false)

    class << self
      def call(server_context:)
        result = InternalDispatch.call(
          method: :get,
          path: "/command_probes.json",
          token: server_context.auth_info.token
        )
        MCP::Tool::Response.new(
          [ { type: "text", text: JSON.generate(result[:body]) } ],
          error: result[:status] >= 400
        )
      end
    end
  end
end

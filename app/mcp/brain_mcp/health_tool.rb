require "json"
require "mcp"

module BrainMcp
  # `brain_health` (B-07, spec/03 §5): Saúde's checks, from the same controller action the page and `brain health --json`
  # use (ADR-0002). Its fixes stay on the page: each is the owner's act (Health::Fix).
  class HealthTool < MCP::Tool
    tool_name "brain_health"
    description "Lista as checagens de Saúde do Brain: nível (ok, aviso ou erro), causa em palavras simples, quando " \
      "rodaram e o conserto de cada uma (somente leitura; os consertos são do dono, na tela Saúde)."
    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)
    input_schema(
      properties: { action: { type: "string", enum: [ "checks" ], description: "checks: as checagens da última rodada" } },
      additionalProperties: false
    )

    class << self
      def call(server_context:, action: "checks")
        result = InternalDispatch.call(method: :get, path: "/configuracoes/saude.json", token: server_context.auth_info.token)

        MCP::Tool::Response.new([ { type: "text", text: JSON.generate(result[:body]) } ], error: result[:status] >= 400)
      end
    end
  end
end

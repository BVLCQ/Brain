require "mcp"

module BrainMcp
  # Stateless Streamable HTTP MCP Rack endpoint mounted at /mcp.
  # Enforces loopback Host/Origin checks (DNS rebinding protection) and
  # per-request Bearer token verification.
  class Endpoint
    INSTRUCTIONS = <<~TEXT.strip
      Brain 3 (sonda Fase 0). Cite sempre a origem e proveniência dos fatos;
      "não consta" é resposta válida; nunca invente fatos; mudanças externas
      e estruturais dependem do dono.
    TEXT

    class << self
      def call(env)
        transport.call(env)
      end

      def transport
        @transport ||= build_transport
      end

      def reset!
        @transport = nil
      end

      private

      def build_transport
        server = MCP::Server.new(
          name: Brain::Constants::MCP_SERVER_NAME,
          version: "0.1.0",
          instructions: INSTRUCTIONS,
          tools: [ ProbeListTool, ProbeCreateTool, HealthTool ]
        )

        MCP::Server::Transports::StreamableHTTPTransport.new(
          server,
          stateless: true,
          enable_json_response: true,
          dns_rebinding_protection: true,
          serve_subscriptions_listen: false,
          token_verifier: Brain::BearerAuth.verifier
        )
      end
    end
  end
end

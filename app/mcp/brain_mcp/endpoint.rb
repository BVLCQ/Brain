require "mcp"

module BrainMcp
  # `/mcp` (spec/03 §5, F-03): the mcp gem's Streamable HTTP transport, stateless, so every POST stands alone and its
  # bearer is verified on arrival (a token revoked a moment ago is refused on its next call, in an open session too).
  # The Host and Origin are checked against loopback (DNS rebinding), behind the app's own guards (config/initializers/
  # local_security.rb). The tools are the catalog's command groups as the caller's token sees them (BrainMcp::Group), and
  # the `instructions` are the short contract.
  class Endpoint
    # What `bin/rails mcp:snapshot` writes, and the test that compares it reads.
    SNAPSHOT = "test/snapshots/mcp_contract.json"

    # The tokens the snapshot lists the tools for: each scope a connection can hold, and an Auto-sync run's (spec/03 §3).
    SNAPSHOT_ACCESS = {
      "read" => { scopes: %w[ read ], presence: "agent" },
      "write" => { scopes: %w[ read write ], presence: "agent" },
      "relay" => { scopes: %w[ read write relay ], presence: "agent" },
      "unattended" => { scopes: %w[ read write ], presence: "unattended" }
    }.freeze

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

      def instructions
        I18n.t("mcp.instructions")
      end

      # The contract an agent meets, as a file (spec/03 §7): the server's name and instructions, and the tool list for
      # each kind of token. A change to a group, its actions, their summaries or the call's shape shows up in its diff.
      def snapshot
        tools = SNAPSHOT_ACCESS.transform_values do |access|
          Group.tools_for(Access.new(token: "", **access)).map { JSON.parse(it.to_h.to_json) }
        end

        { "server" => { "name" => Brain::Constants::MCP_SERVER_NAME, "instructions" => instructions }, "tools" => tools }
      end

      private
        def build_transport
          server = MCP::Server.new(
            name: Brain::Constants::MCP_SERVER_NAME,
            version: Brain::Constants::VERSION,
            instructions: instructions,
            # The command layer judges every param, in PT-BR, as the JSON face does; the gem checks only the call's shape.
            configuration: MCP::Configuration.new(validate_tool_call_arguments: false)
          )
          server.tools_list_handler do |params, server_context:|
            Group.tools_for(Access.from(server_context&.auth_info), calling: params.is_a?(Hash) && params.key?(:name))
          end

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

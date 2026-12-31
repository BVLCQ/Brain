require "mcp"

module BrainMcp
  # `/mcp` (spec/03 §5, F-03): the mcp gem's Streamable HTTP transport, stateless, so every POST stands alone and its
  # bearer is verified on arrival (a token revoked a moment ago is refused on its next call, in an open session too).
  # The Host and Origin are checked against loopback (DNS rebinding), behind the app's own guards (config/initializers/
  # local_security.rb). The tools are the catalog's command groups as the caller's token sees them (BrainMcp::Group) and
  # Brain 2's read tools (BrainMcp::ReadTools), the `instructions` are the short contract, the prompts are Brain 2's
  # skills (BrainMcp::Prompts) and the resources are `brain://contract`, the extraction templates and the ICE rubric
  # (BrainMcp::Resources).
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

      # The contract an agent meets, as a file (spec/03 §7): the server's name and instructions, the tool list for each
      # kind of token, the prompts and the resources. A change to a group, its actions, their summaries, the call's shape,
      # a prompt's name or description or a resource's address shows up in its diff.
      def snapshot
        tools = SNAPSHOT_ACCESS.transform_values do |access|
          tools_for(Access.new(token: "", **access)).map { JSON.parse(it.to_h.to_json) }
        end

        { "server" => { "name" => Brain::Constants::MCP_SERVER_NAME, "instructions" => instructions }, "tools" => tools,
          "prompts" => Prompts.all.map { JSON.parse(it.to_h.to_json) },
          "resources" => Resources.entries.map { { "uri" => it.uri, "name" => it.name, "extension" => it.extension }.compact } }
      end

      # The tools a token's list holds, by name: the catalog's groups (BrainMcp::Group) and Brain 2's read tools
      # (BrainMcp::ReadTools). On a call (`calling`) both list everything, so a call the token may not make reaches the
      # command layer's own refusal.
      def tools_for(access, calling: false)
        (Group.tools_for(access, calling:) + ReadTools.tools_for(access, calling:)).sort_by(&:name_value)
      end

      private
        # The gem's hook around each request's handler, with the method it serves (`instrumentation_data[:method]`): kept
        # for the request's own thread or fiber, and put back after, so a nested or a concurrent request never reads
        # another's. Anything not marked a call is listed as the token's (fail closed).
        def handling(data, &handler)
          state = ActiveSupport::IsolatedExecutionState
          previous = state[:brain_mcp_method]
          state[:brain_mcp_method] = data[:method]
          handler.call
        ensure
          state[:brain_mcp_method] = previous
        end

        def handling?(method)
          ActiveSupport::IsolatedExecutionState[:brain_mcp_method] == method
        end

        def build_transport
          # The hook reads the prompts of the moment for every request (P4-12), so it needs the server; the gem merges
          # the configuration it is handed into a copy of its own, so the hook is set on the server's copy, after the
          # server is built (a hook handed in the constructor would see nil, a writer on ours, nothing at all).
          configuration = MCP::Configuration.new(validate_tool_call_arguments: false)
          server = MCP::Server.new(
            name: Brain::Constants::MCP_SERVER_NAME,
            version: Brain::Constants::VERSION,
            instructions: instructions,
            prompts: Prompts.all,
            configuration: configuration
          )
          server.configuration.around_request = request_hook(server)

          server.tools_list_handler do |_params, server_context:|
            tools_for(Access.from(server_context&.auth_info), calling: handling?(MCP::Methods::TOOLS_CALL))
          end

          server.resources_list_handler { Resources.list }
          server.resources_read_handler { |params| Resources.read(params) }

          MCP::Server::Transports::StreamableHTTPTransport.new(
            server,
            stateless: true,
            enable_json_response: true,
            dns_rebinding_protection: true,
            serve_subscriptions_listen: false,
            max_request_bytes: Brain::Commands::Declaration::BODY_MAX,
            token_verifier: Brain::BearerAuth.verifier
          )
        end

        # The hook around every request: the method it serves, for `handling`, and the prompts of the moment (P4-12).
        # The gem serves a fixed list, built once; an extension turned on (or off) must show its skill (or take it out)
        # at the next call, without a restart, so every request reads the list again, by name as the gem keeps it —
        # the tools and the resources do the same through their own handlers. So is its name, which the switch from Brain 2
        # changes (P9-03b).
        def request_hook(server)
          lambda do |data, &handler|
            handling(data) do
              server.prompts = Prompts.all.index_by(&:name_value)
              server.name = Harness.server_name
              handler.call
            end
          end
        end
    end
  end
end

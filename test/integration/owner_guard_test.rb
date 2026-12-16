require "test_helper"

# Every action of the app is the owner's alone unless it opens itself to agents (#213, spec/01 §8). An agent's token
# passes authentication on any JSON request, whatever its scopes, so this sweeps the whole route table: each action
# behind ApplicationController either is a declared agent face, signs the owner in, or refuses the token with 403
# `forbidden_presence` before it reads anything. A route added later with no entry here fails the sweep until someone
# decides which it is.
class OwnerGuardTest < ActionDispatch::IntegrationTest
  include QueryCounting, TestExtension

  # The test-only extension is on, so its page and settings panel are owner pages to sweep too (P2-12).
  setup :turn_on_test_extension

  # The command layer's JSON face (ADR-0002): the CLI's and /mcp's routes, which check the token's scopes themselves.
  AGENT_FACES = %w[ command_probes#index command_probes#create ].freeze

  # The routes that open the owner's session, so they run before there is one.
  SIGN_IN = %w[ sessions#create dev/sessions#create ].freeze

  # A held record for each route that names one, so each refused action would have had something to read.
  SAMPLES = {
    "goal" => { id: "GOAL-91" },
    "project" => { id: "PROJ-91.1" },
    "proposal" => { id: "PROP-0901" },
    "question" => { id: "ASK-0901" },
    "task" => { id: "TASK-0901" },
    "person" => { id: "marina-demo" },
    "decision" => { id: "DEC-0901" },
    "win" => { id: "WIN-0901" },
    "document" => { id: "SRC-0901" },
    "document_reveal" => { document_id: "SRC-0901" },
    "document_download" => { document_id: "SRC-0901" },
    "extension_page" => { path: "fornadas" },
    "settings_panel" => { panel: "fornadas" }
  }.freeze

  # Every token an agent may hold (spec/01 §8): read, write, relaying approvals, and an Auto-sync run's. A token carries
  # scopes only, so the HTTP layer gives none of them a presence; each is refused the same way.
  TOKENS = {
    "agente-leitura" => { client_id: "claude-code", scopes: %w[ read ] },
    "agente-escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay-approvals ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ] }
  }.freeze

  test "refuses every agent token on every owner action, by .json and by Accept, before any query" do
    assert_operator owner_routes.size, :>=, 30, "the sweep found too few routes to be the whole table"

    Brain::BearerAuth.with_tokens(TOKENS) do
      TOKENS.each_key do |token|
        owner_routes.each do |route|
          [ [ path_for(route, format: :json), {} ], [ path_for(route), { "Accept" => "application/json" } ] ].each do |path, headers|
            queries = queries_in { process route.verb.downcase.to_sym, path, headers: headers.merge("Authorization" => "Bearer #{token}") }

            assert_response :forbidden, "#{route.verb} #{path} with #{token}"
            assert_equal({ "ok" => false, "error" => { "code" => "forbidden_presence", "message" => Brain::Error::ForbiddenPresence.new.message } },
              response.parsed_body, path)
            assert_equal 0, queries, "#{route.verb} #{path} with #{token} queried before refusing"
          end
        end
      end
    end
  end

  # With the sweep above, the routes open to a token are exactly the two lists: no more, and none listed by mistake.
  test "leaves open to a token only the routes it lists, each of which exists" do
    open = app_routes.select { endpoint(it).in?(AGENT_FACES + SIGN_IN) }
    assert_equal (AGENT_FACES + SIGN_IN).sort, open.map { endpoint(it) }.uniq.sort

    Brain::BearerAuth.with_tokens(TOKENS) do
      open.each do |route|
        reset!
        process route.verb.downcase.to_sym, path_for(route, format: :json), headers: { "Authorization" => "Bearer agente-escrita" }

        assert_not_equal "forbidden_presence", response.parsed_body.try(:dig, "error", "code"), endpoint(route)
        assert_not_equal 403, response.status, endpoint(route)
      end
    end
  end

  test "lets an agent's token through the command layer's JSON face" do
    CommandProbeStore.reset!

    Brain::BearerAuth.with_tokens(TOKENS) do
      get command_probes_path(format: :json), headers: { "Authorization" => "Bearer agente-leitura" }
      assert_response :success
      assert_equal 2, response.parsed_body.dig("data", "count")

      post command_probes_path, params: { command_probe: { title: "Conferir o fermento" } }.to_json,
        headers: { "Authorization" => "Bearer agente-escrita", "Accept" => "application/json", "Content-Type" => "application/json" }
      assert_response :created
      assert_equal "Conferir o fermento", response.parsed_body.dig("data", "title")
    end
  end

  test "opens the owner's session before there is a presence, and asks for the code without one" do
    get new_session_path
    assert_response :unauthorized

    get dev_session_path
    assert_redirected_to "/"
  end

  test "shows the owner every page it refuses an agent" do
    sign_in_as_owner

    owner_routes.select { it.verb == "GET" }.each do |route|
      get path_for(route)

      assert_response :success, path_for(route)
    end
  end

  test "asks for the session, not presence, when a request carries neither session nor token" do
    owner_routes.select { it.verb == "GET" }.each do |route|
      get path_for(route, format: :json)

      assert_response :unauthorized, route.name
      assert_equal "unauthorized", response.parsed_body.dig("error", "code")
    end
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    # The routes Brain's own controllers answer; Rails's (Active Storage, Turbo, /up), /release and /mcp sit outside
    # ApplicationController.
    def app_routes
      Rails.application.routes.routes.select do |route|
        route.defaults[:controller] && "#{route.defaults[:controller].camelize}Controller".safe_constantize.then { it && it < ApplicationController }
      end
    end

    def owner_routes
      @owner_routes ||= app_routes.reject { endpoint(it).in?(AGENT_FACES + SIGN_IN) }
    end

    def endpoint(route)
      route.defaults.values_at(:controller, :action).join("#")
    end

    # The route's path with its sample filled in. A format the path has no segment for (the root's) goes in the query.
    def path_for(route, format: nil)
      parts = route.required_parts.any? ? SAMPLES.fetch(route.name) { flunk "no sample for #{route.name}: add one to SAMPLES" } : {}

      if format.nil? || route.parts.include?(:format)
        route.format(parts.merge(format:).compact)
      else
        "#{route.format(parts)}?format=#{format}"
      end
    end
end

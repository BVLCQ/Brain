require "test_helper"

# Every action of the app is the owner's alone unless it opens itself to agents (#213, spec/01 §8). An agent's token
# passes authentication on any JSON request, whatever its scopes, so this sweeps the whole route table: each action
# behind ApplicationController either is a declared agent face, signs the owner in, or refuses the token with 403
# `forbidden_presence` before it reads anything. A route added later with no entry here fails the sweep until someone
# decides which it is.
class OwnerGuardTest < ActionDispatch::IntegrationTest
  include QueryCounting, TestExtension, QuickNotes

  # The test-only extension is on, so its page and settings panel are owner pages to sweep too (P2-12); so is the
  # `processes` extension, whose command's form is an owner page (P3-11a).
  setup :turn_on_test_extension
  setup { acting_as(:owner) { extensions(:processes).turn_on } }
  setup { turn_on "brain2_import" }

  # The command layer's JSON face (ADR-0002): every declared command, whose controller opens its action to agents and
  # checks the token's scope and voice (Commandable). The catalog is the one list; Saúde's checks are `brain health
  # --json` and `brain_health` (B-07), and its fixes are commands the model keeps from an agent alone (P3-16e).
  # The commands extensions register (P3-02) go through one door, which answers each by the catalog's entry for it and
  # is the owner's alone for any path the catalog does not list (`not_found`, test/integration/extension_commands_test.rb).
  AGENT_FACES = (Brain::Commands::Catalog.declarations.map { "#{it.controller_path}##{it.action}" } + %w[ extension_commands#call ]).freeze

  # The routes that open the owner's session, so they run before there is one.
  SIGN_IN = %w[ sessions#create dev/sessions#create ].freeze

  # Pages open to anyone because they show nothing of the owner's: the installable app's offline page, which the service
  # worker fetches with no cookies (Q-12). Rails' manifest and service worker sit outside ApplicationController.
  # The phone's pairing page is nobody's yet, and answers at the phone's door alone (PhoneDoorTest).
  PUBLIC = %w[ offline#show phones#create phones#ended phones#refused phones#show ].freeze

  # The doors a token alone opens that declared no command (Authentication: `allow_unauthenticated_access`, the lower
  # door): the recall hook (P5-06, spec/05 §5), which verifies the harness's token and its `read` scope itself, before
  # anything is read, and which the owner's session is no way into (test/integration/recall_hook_test.rb). So it is
  # neither an owner action the sweep refuses nor signed in; it is swept as neither, and the test below holds it open
  # to a token, as the command face is.
  TOKEN_DOORS = %w[ hooks/recalls#create ].freeze

  # A held record for each route that names one, so each refused action would have had something to read.
  SAMPLES = {
    "goal" => { id: "GOAL-91" },
    "setup_step" => { step: "voce" },
    "setup_skip" => { step: "sobre" },
    "project" => { id: "PROJ-91.1" },
    "proposal" => { id: "PROP-0901" },
    "question" => { id: "ASK-0901" },
    "export" => { id: "PUB-0001" }, "export_sending" => { export_id: "PUB-0001" },
    "task" => { id: "TASK-0901" },
    "edit_task" => { id: "TASK-0901" },
    "due_task" => { id: "TASK-0901" },
    "new_task_closure" => { task_id: "TASK-0901" },
    "task_closure" => { task_id: "TASK-0901" },
    "task_reopening" => { task_id: "TASK-0906" },
    "task_drop" => { task_id: "TASK-0901" },
    "task_parking" => { task_id: "TASK-0901" },
    "task_due_confirmation" => { task_id: "TASK-0903" },
    "task_move" => { task_id: "TASK-0901" },
    "new_project_deliverable" => { project_id: "PROJ-91" },
    "project_deliverables" => { project_id: "PROJ-91" },
    "edit_goal" => { id: "GOAL-91" }, "goal_closure" => { goal_id: "GOAL-91" },
    "goal_export_folder" => { goal_id: "GOAL-91" },
    "goal_projects" => { goal_id: "GOAL-91" }, "new_goal_project" => { goal_id: "GOAL-91" },
    "plan_project" => { id: "PROJ-91" }, "edit_plan_project" => { id: "PROJ-91" }, "project_closure" => { project_id: "PROJ-91" },
    "deliverable" => { id: "PROJ-91.1" }, "edit_deliverable" => { id: "PROJ-91.1" },
    "deliverable_state" => { deliverable_id: "PROJ-91.1" }, "edit_deliverable_state" => { deliverable_id: "PROJ-91.1" },
    "progress_declaration" => { node_id: "GOAL-91" }, "new_progress_declaration" => { node_id: "GOAL-91" },
    "form_options" => { source: "people" },
    "person" => { id: "marina-demo" },
    "edit_person" => { id: "marina-demo" },
    "person_aliases" => { person_id: "marina-demo" },
    "edit_person_aliases" => { person_id: "marina-demo" },
    "person_merge" => { person_id: "caio-demo" },
    "new_person_merge" => { person_id: "caio-demo" },
    "decision_supersession" => { decision_id: "DEC-0903" },
    "new_decision_supersession" => { decision_id: "DEC-0903" },
    "edit_win" => { id: "WIN-0901" },
    "decision" => { id: "DEC-0901" },
    "win" => { id: "WIN-0901" },
    "document" => { id: "SRC-0901" },
    "document_reveal" => { document_id: "SRC-0901" },
    "document_rereading" => { document_id: "SRC-0901" },
    "document_download" => { document_id: "SRC-0901" },
    # The pipeline's commands on an original (P4-06).
    "document_text" => { document_id: "SRC-0901" }, "document_artifact" => { document_id: "SRC-0901" },
    "document_processing" => { document_id: "SRC-0901" }, "document_discard" => { document_id: "SRC-0901" },
    "document_seen" => { document_id: "SRC-0901" },
    # The quick note's form (P3-12b), over Documentos, names no record.
    "new_documents_note" => {}, "document_note" => { document_id: "SRC-0905" }, "edit_document_note" => -> { { document_id: quick_note.code } },
    "extension_page" => { path: "fornadas" },
    "extension_command" => { path: "batches/bake" },
    # The form of an extension's command with a control on the owner's page (P3-11a): the processes' extension is on for it.
    "extension_command_form" => { path: "processes/add" },
    # The Core's doc-link forms over the processes' record page (P3-11c): the processes' extension is on for them, and
    # the Desligar form needs the link it lifts, made once as the owner.
    "documents_doc_link_form" => { target: "PROC-0091" },
    "documents_doc_unlink_form" => -> { doc_link_sample.then { { target: "PROC-0091", ref: it.ref } } },
    "settings_panel" => { panel: "fornadas" },
    "new_settings_extension_installation" => { extension_name: "processes" },
    "settings_extension_installation" => { extension_name: "processes" },
    "settings_extension_offer" => { token: "a" * 32 }, "settings_extension_offer_installation" => { extension_offer_token: "a" * 32 },
    **%w[ settings_extension_draft_preview new_settings_extension_draft_publication new_settings_extension_draft_removal settings_extension_draft_removal ].index_with { { extension_draft_name: "pedidos_demo" } },
    "new_settings_extension_activation" => { extension_name: "processes" },
    "settings_extension_activation" => { extension_name: "processes" },
    "new_settings_extension_deactivation" => { extension_name: "processes" },
    "settings_extension_deactivation" => { extension_name: "processes" },
    "new_settings_extension_removal" => { extension_name: "processes" },
    "settings_extension_removal" => { extension_name: "processes" },
    # One that is not loaded and left its key: its page is there, to take the key back.
    "settings_extension_network" => -> { network_sample }, "settings_extension_credential" => -> { network_sample },
    "settings_native_extension" => { name: "forno_painel" },
    "settings_health_finding_fix" => { finding_check: "instance" },
    "event_undo" => { event_id: 1 },
    "conversation" => { id: 9101 },
    "edit_conversation" => { id: 9101 },
    "memory_mental_model" => { id: "mm-proj-91" },
    "settings_agents_access_token" => { id: 1 },
    # Conectar, Desconectar, Testar agora and the config folder of one of the agents (P4-08).
    "settings_agent_connection" => { agent: "codex" }, "settings_agent_probe" => { agent: "codex" },
    "settings_agent_config_folder" => { agent: "codex" }, "settings_agent_scopes" => { agent: "codex" },
    "settings_agent_rule" => { agent: "codex" },
    # A fact's runs for the acts on a run: an agent alone may retry a fact's run, never the demo's, an owner act (P3-06).
    "run" => { id: 9101 },
    "run_retry" => { run_id: 9111 },
    "run_resumption" => { run_id: 9112 },
    "run_cancellation" => { run_id: 9111 },
    # Revisão's writes (P3-08).
    "proposal_acceptance" => { proposal_id: "PROP-0901" }, "proposal_rejection" => { proposal_id: "PROP-0901" },
    "question_answer" => { question_id: "ASK-0901" }, "question_messages" => { question_id: "ASK-0901" }, "question_drop" => { question_id: "ASK-0901" },
    # The questions loop's writes (P4-10): how the agent applied an answer, and the owner's resume of the answered question.
    "question_application" => { question_id: "ASK-0902" }, "question_resumption" => { question_id: "ASK-0902" },
    "task_merge" => { task_id: "TASK-0904" }, "task_not_duplicate" => { task_id: "TASK-0904" },
    # Configurações' writes (P3-13).
    "edit_settings_profile_area" => { slug: "producao" },
    "settings_profile_area" => { slug: "producao" },
    "settings_number_key" => { page: "pessoas" },
    "settings_memory_key" => { slot: "llm" },
    "settings_routine_shift" => { id: 1 },
    # The demo's fixtures hold no source, so the owner's edit page gets one made for the test.
    "edit_settings_source_entry" => -> { { id: Source.find_or_create_by!(kind: "slack", key: "slack-guarda") { it.window = "2d" }.id } },
    "settings_source_entry" => { id: 1 },
    "settings_repository_entry" => { id: 1 },
    "settings_door_switch" => { door: "backup" },
    "settings_phones_device" => { id: 1 }
  }.freeze

  # The routes that sit outside ApplicationController, and so outside the sweep, each named once: Rails's health check,
  # the deploy's release page (ActionController::API), /mcp (McpController, over a transport that checks its own tokens), Action Cable's
  # mount for Turbo Streams (its own guard: ApplicationCable::Connection opens it on the owner's session alone and
  # refuses any bearer token, test/channels/application_cable/connection_test.rb), turbo-rails's native navigation, and
  # the installable app's manifest and service worker (Rails::PwaController, GET only; Q-12), which a browser fetches
  # without cookies and which hold nothing of the owner's.
  # A controller on Base or API, a mounted engine or a Rack app added later is a name not listed here, and fails the
  # sweep until someone decides. Active Storage draws no routes (#231), so one of its routes drawn again fails here by
  # its controller#action.
  OUTSIDE = %w[ /cable mcp#serve rails/health#show rails/pwa#manifest rails/pwa#service_worker releases#show turbo/* ].freeze

  # Every token an agent may hold (spec/01 §8): read, write, relaying approvals, and an Auto-sync run's. A token carries
  # scopes only, so the HTTP layer gives none of them a presence; each is refused the same way.
  TOKENS = {
    "agente-leitura" => { client_id: "claude-code", scopes: %w[ read ] },
    "agente-escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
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

  # Production checks a form's authenticity token before anything else (spec/01 §8), and the test environment turns
  # that check off. With it on, as in production, a token's write is refused by that check with 422, and its read by
  # the presence check with 403: either way before any query.
  test "refuses every agent token on every owner action before any query with forgery protection on, as in production" do
    with_forgery_protection do
      Brain::BearerAuth.with_tokens(TOKENS) do
        TOKENS.each_key do |token|
          owner_routes.each do |route|
            path = path_for(route, format: :json)
            queries = queries_in { process route.verb.downcase.to_sym, path, headers: { "Authorization" => "Bearer #{token}" } }

            if route.verb == "GET"
              assert_response :forbidden, "#{route.verb} #{path} with #{token}"
              assert_equal "forbidden_presence", response.parsed_body.dig("error", "code"), path
            else
              assert_response :unprocessable_content, "#{route.verb} #{path} with #{token}"
            end
            assert_equal 0, queries, "#{route.verb} #{path} with #{token} queried before refusing"
          end
        end
      end
    end
  end

  # The sweep covers what inherits from ApplicationController, so everything else must be a route named in OUTSIDE.
  test "sweeps every route but the ones it names outside ApplicationController" do
    outside = Rails.application.routes.routes.to_a - app_routes

    assert_equal OUTSIDE, outside.map { outside_name(it) }.uniq.sort
  end

  # The sweep's zero is a count that can be more than zero: the same counter, on a page the owner reads.
  test "counts the queries of a page the owner reads, so the sweep's zero is a real one" do
    sign_in_as_owner

    assert_operator queries_in { get people_path }, :>, 0
    assert_response :success
  end

  # With the sweep above, the routes open to a token are exactly the commands, the doors it alone opens and the
  # sign-in routes: no more, and none listed by mistake.
  test "leaves open to a token only the routes it lists, each of which exists" do
    open = app_routes.select { endpoint(it).in?(AGENT_FACES + TOKEN_DOORS + SIGN_IN + PUBLIC) }
    assert_equal (AGENT_FACES + TOKEN_DOORS + SIGN_IN + PUBLIC).sort, open.map { endpoint(it) }.uniq.sort

    stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]") # Procurar atualização looks at it
    Brain::BearerAuth.with_tokens(TOKENS) do
      open.each do |route|
        reset!
        process route.verb.downcase.to_sym, path_for(route, format: :json), headers: { "Authorization" => "Bearer agente-escrita" }

        # A gated command's gate may still refuse the agent alone (`gate_required`, P3-04): that is the gate, not the guard.
        code = response.parsed_body.try(:dig, "error", "code")
        assert_not_equal "forbidden_presence", code, endpoint(route)
        assert_not_equal 403, response.status, endpoint(route) unless code == "gate_required"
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
      # The setup's own address is no page: it goes to the step to resume at (P8-04a). The demo's goes to its card (P8-04l).
      follow_redirect! if route.name.in?(%w[ setup setup_demo ])

      # How to put Brain on a phone's home screen is a page of the phone's alone (P8-18).
      assert_response route.name == "phone_icon" ? :not_found : :success, path_for(route)
    end
  end

  test "asks for the session, not presence, when a request carries neither session nor token" do
    owner_routes.select { it.verb == "GET" }.each do |route|
      Paced::STORE.clear # so many calls of a stranger's would be too many
      get path_for(route, format: :json)

      assert_response :unauthorized, route.name
      assert_equal "unauthorized", response.parsed_body.dig("error", "code")
    end
  end

  private
    def network_sample
      Extension.find_or_create_by!(name: "rede_guarda") { it.version = "1.0.0" }
      Credential.find_or_create_by!(key: "extension.rede_guarda.api.forno.example") { it.value = "chave-demo" }
      { extension_name: "rede_guarda" }
    end

    def sign_in_as_owner
      get dev_session_path
    end

    # The routes Brain's own controllers answer; Rails's (Turbo, /up), /release and /mcp sit outside
    # ApplicationController.
    def app_routes
      Rails.application.routes.routes.select do |route|
        route.defaults[:controller] && "#{route.defaults[:controller].camelize}Controller".safe_constantize.then { it && it < ApplicationController }
      end
    end

    # A route outside the sweep by what answers it: a path for a mount, a namespace for Turbo's controllers, and
    # controller#action for any other controller.
    def outside_name(route)
      controller, path = route.defaults[:controller], route.path.spec.to_s.delete_suffix("(.:format)")

      if controller.nil? then path
      elsif controller.start_with?("turbo/") then "turbo/*"
      else endpoint(route)
      end
    end

    def with_forgery_protection
      allowed, ActionController::Base.allow_forgery_protection = ActionController::Base.allow_forgery_protection, true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = allowed
    end

    def owner_routes
      @owner_routes ||= app_routes.reject { endpoint(it).in?(AGENT_FACES + TOKEN_DOORS + SIGN_IN + PUBLIC) }
    end

    def endpoint(route)
      route.defaults.values_at(:controller, :action).join("#")
    end

    # A route's name, or the one its path is named by (PATCH /tarefas/:id is the route `task`, and POST of a nested resource the
    # one of its GET).
    def name_of(route)
      route.name || Rails.application.routes.routes.find { it.name && it.path.spec.to_s == route.path.spec.to_s }&.name
    end

    # The route's path with its sample filled in. A format the path has no segment for (the root's) goes in the query,
    # and so does a sample key the path has no segment for (the Desligar form's ref, P3-11c): `Route#format` drops it.
    def path_for(route, format: nil)
      parts = route.required_parts.any? ? SAMPLES.fetch(name_of(route)) { flunk "no sample for #{name_of(route)}: add one to SAMPLES" } : {}
      parts = instance_exec(&parts) if parts.respond_to?(:call)

      in_path = parts.slice(*route.parts)
      in_path[:format] = format if format && route.parts.include?(:format)
      query = parts.except(*route.parts)
      query[:format] = format if format && !route.parts.include?(:format)

      "#{route.format(in_path)}#{"?#{query.to_query}" if query.any?}"
    end

    # The link the Desligar form lifts (P3-11c), made once as the owner: the same ref on the same record is linked once.
    def doc_link_sample
      @doc_link_sample ||= acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: "https://example.com/amostra-do-desligar") }
    end
end

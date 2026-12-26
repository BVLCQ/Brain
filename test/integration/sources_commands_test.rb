require "test_helper"

# The agent's side of Fontes (P4-07; G-03, spec/07 §7): `sources.list` says what to read and from when, worked out by
# Brain, `sources.report` says how each read went, and `sources.repos_fetch` fetches the repositories through the
# `git_repos` extension (part B). Each is held to every presence: the owner, an agent alone, an
# agent relaying him, an unattended run, and a token that only reads. What is read, and the repositories followed, stay
# the present owner's on every face, MCP included.
class SourcesCommandsTest < ActionDispatch::IntegrationTest
  # The list gives its times in the machine's zone, pinned (Brasília, -03:00), wherever the suite runs.
  include McpCalls, MachineZone, GitFixtures

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze

  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    BrainMcp::Endpoint.reset!
    %w[ slack jira ].each { Extension.create!(name: it, version: "1.0.0", enabled: true) }
    extensions(:google).update!(enabled: true)
    acting_as(:owner) do
      @slack = Source.add(kind: "slack", key: "slack-padaria", window: "2d", read_tools: [ "mcp__conector__ler_canal" ])
      @jira = Source.add(kind: "jira", key: "jira-reforma", window: "1w", read_tools: [ "mcp__conector__buscar" ])
      @off = Source.add(kind: "slack", key: "slack-antigo").tap { it.revise(enabled: false) }
      @gmail = Source.add(kind: "gmail", key: "caixa-da-padaria")
      @doc = Source.add(kind: "drive-doc", key: "receita-do-pao")
    end
    extensions(:google).update!(enabled: false)
  end

  # -- sources.list -------------------------------------------------------------------------------------------------------

  test "lists the sources to read with where each read starts, and those left out with why" do
    @jira.update_columns(last_pulled_at: 1.day.ago, consecutive_failures: 1, last_error: "timeout")

    as_token("leitura") { get_json sources_reading_path }

    assert_response :success
    data = response.parsed_body["data"]
    assert_equal [ "jira-reforma", "slack-padaria" ], data["sources"].pluck("key")
    jira, slack = data["sources"]
    assert_equal [ "2026-12-17T05:00:00-03:00", 26, "2026/12/17 05:00", 1, "timeout", [ "mcp__conector__buscar" ] ],
      jira.values_at("since", "hours", "jql", "consecutive_failures", "last_error", "read_tools")
    assert_equal "desde a última leitura (2026-12-17 07:00), com 2h de sobreposição", jira["why"]
    assert_equal [ "2026-12-16T07:00:00-03:00", 48, Time.utc(2026, 12, 16, 10).to_i, "primeira leitura: a janela de 2d para trás" ],
      slack.values_at("since", "hours", "epoch", "why")
    assert_equal [ [ "caixa-da-padaria", "extensao_desligada" ], [ "receita-do-pao", "extensao_desligada" ], [ "slack-antigo", "desligada" ] ],
      data["left_out"].map { it.values_at("key", "reason") }.sort
    assert_equal "2 fontes a ler. 3 ficam de fora (desligadas, ou a extensão que as lê está desligada ou não está neste Brain).", response.parsed_body["summary"]
  end

  test "lists a source read on change with no start, once its extension is on" do
    extensions(:google).update!(enabled: true)

    as_token("auto-sync") { get_json sources_reading_path }

    doc = response.parsed_body["data"]["sources"].find { it["key"] == "receita-do-pao" }
    assert_equal [ true, nil, nil, nil, "lida na mudança, sem janela" ], doc.values_at("read_on_change", "since", "epoch", "hours", "why")
    assert_equal [ "slack-antigo" ], response.parsed_body["data"]["left_out"].pluck("key")
  end

  test "gives the agent that asks its own read tools: the owner's list, else its kind's, and a round's by the agent it runs" do
    extensions(:google).update!(enabled: true)
    round = acting_as(:owner) { AutoSync.start_now }.tap { it.update!(arguments: { "harness" => harnesses(:claude_code).id }) }
    claude, codex, other = acting_as(:owner) do
      [ { harness: harnesses(:claude_code) }, { name: "codex" }, { name: "Agente da padaria" } ].map { AccessToken.issue(scopes: %w[ read ], **it).token }
    end
    night = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync run-#{round.id}", expires_at: 1.hour.from_now) }.token
    gmail = %w[ mcp__claude_ai_Gmail__search_threads mcp__claude_ai_Gmail__get_thread ]

    assert_equal [ [ gmail, [ "mcp__conector__ler_canal" ] ] ] * 2, [ claude, night ].map { tools_given(it) }
    assert_equal [ [ [], [ "mcp__conector__ler_canal" ] ] ] * 2, [ codex, other ].map { tools_given(it) }, "no other agent has proven connectors"

    harnesses(:claude_code).update_columns(slug: "claude-da-loja")
    named = acting_as(:owner) { AccessToken.issue(scopes: %w[ read ], name: "claude-code").token }
    assert_equal [ gmail, [ "mcp__conector__ler_canal" ] ], tools_given(named), "a token named after an agent Brain knows, with no harness"
  end

  test "leaves out a source whose kind no extension here reads, and says so" do
    Source.new(kind: "balcao", key: "caderno-da-loja", window: "2d").save!(validate: false)

    as_token("agente") { get_json sources_reading_path }

    left = response.parsed_body["data"]["left_out"].find { it["key"] == "caderno-da-loja" }
    assert_equal [ "balcao", "sem_extensao" ], left.values_at("kind", "reason")
    Source.find_by!(kind: "balcao").update_columns(enabled: false)
    as_token("agente") { get_json sources_reading_path }
    assert_equal "desligada", response.parsed_body["data"]["left_out"].find { it["kind"] == "balcao" }["reason"], "his switch is said first"
    as_token("auto-sync") { post_json sources_reports_path, { source_key: "caderno-da-loja", outcome: "novidades" } }
    assert_equal [ "validation", "source_key" ], response.parsed_body["error"].values_at("code", "field")
  end

  test "answers the list in every presence, on the JSON face only, and writes nothing" do
    %w[ agente agente-relay auto-sync leitura ].each do |token|
      assert_no_difference -> { Event.count } do
        as_token(token) { get_json sources_reading_path }
      end
      assert_response :success, token
    end

    get dev_session_path
    get "#{sources_reading_path}.json"
    assert_response :success
    get sources_reading_path
    assert_response :not_acceptable
  end

  # -- sources.report -----------------------------------------------------------------------------------------------------

  test "records a good read for Auto-sync, sourced to the source, and the list starts the next one there" do
    @slack.update_columns(consecutive_failures: 1, last_error: "timeout")

    as_token("auto-sync") { post_json sources_reports_path, { source_key: "slack-padaria", outcome: "novidades" } }

    assert_response :success
    assert_equal [ 0, nil, false ], response.parsed_body.dig("data", "source").values_at("consecutive_failures", "last_error", "failing")
    assert_equal "slack-padaria: leitura registrada, com novidades.", response.parsed_body["summary"]
    assert_equal [ "source_read", "unattended", "observado", "slack-padaria" ], Event.order(:id).last.then { [ it.action, it.presence, it.prov, it.source ] }

    as_token("auto-sync") { get_json sources_reading_path }
    assert_equal "2026-12-18T05:00:00-03:00", response.parsed_body["data"]["sources"].find { it["key"] == "slack-padaria" }["since"]
  end

  test "counts failures in a row, says when Saúde warns, and a good read clears them" do
    as_token("agente") { post_json sources_reports_path, { source_key: "jira-reforma", outcome: "falhou", error: "401 do conector" } }
    assert_equal "jira-reforma: falha registrada (1 seguida).", response.parsed_body["summary"]

    as_token("auto-sync") { post_json sources_reports_path, { source_key: "jira-reforma", outcome: "falhou", error: "401 do conector" } }
    assert_equal "jira-reforma: falha registrada (2 seguidas). Duas falhas seguidas: a Saúde avisa o dono.", response.parsed_body["summary"]
    assert response.parsed_body.dig("data", "source", "failing")
    finding = Health::Checks.sources
    assert_equal [ "aviso", "failing" ], [ finding.level, finding.reason ]
    assert_includes finding.cause, "jira jira-reforma"

    as_token("agente") { post_json sources_reports_path, { source_key: "jira-reforma", outcome: "sem_novidade" } }
    assert_equal "jira-reforma: leitura registrada, sem novidade (não é falha).", response.parsed_body["summary"]
    assert_equal "ok", Health::Checks.sources.level
  end

  test "takes the relayed owner's report and his own, and refuses a token that only reads" do
    as_token("agente-relay") { post_json sources_reports_path, { source_key: "slack-padaria", outcome: "novidades", quote: "li o canal da padaria" } }
    assert_response :success
    assert_equal [ "agent", "li o canal da padaria" ], Event.order(:id).last.then { [ it.presence, it.quote ] }

    get dev_session_path
    post "#{sources_reports_path}.json", params: { source_key: "slack-padaria", outcome: "sem_novidade" }.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :success
    assert_equal "owner", Event.order(:id).last.presence

    assert_no_difference -> { Event.count } do
      as_token("leitura") { post_json sources_reports_path, { source_key: "slack-padaria", outcome: "novidades" } }
    end
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
  end

  test "refuses a source not on Fontes, one that is off, one whose extension is off, a failure with no message, and a bad outcome" do
    [
      [ { source_key: "slack-outra", outcome: "novidades" }, :not_found, "not_found", nil ],
      [ { source_key: "slack-antigo", outcome: "novidades" }, :unprocessable_content, "validation", "source_key" ],
      [ { source_key: "caixa-da-padaria", outcome: "novidades" }, :unprocessable_content, "validation", "source_key" ],
      [ { source_key: "slack-padaria", outcome: "falhou" }, :unprocessable_content, "validation", "error" ],
      [ { source_key: "slack-padaria", outcome: "vazia" }, :bad_request, "usage", "outcome" ],
      [ { source_key: "slack-padaria", outcome: "novidades", key: "x" }, :bad_request, "usage", "key" ],
      [ { source_key: "s" * 65, outcome: "novidades" }, :bad_request, "usage", "source_key" ]
    ].each do |body, status, code, field|
      assert_no_changes -> { [ Event.count, Source.sum(:consecutive_failures), Source.maximum(:last_pulled_at) ] } do
        as_token("agente") { post_json sources_reports_path, body }
      end
      assert_response status, body.inspect
      assert_equal [ code, field ], response.parsed_body["error"].values_at("code", "field"), body.inspect
    end

    as_token("agente") { post_json sources_reports_path, { source_key: "slack-outra", outcome: "novidades" } }
    assert_equal "source_read: a fonte 'slack-outra' não está em Fontes: fonte que não está na lista não se lê", response.parsed_body.dig("error", "message")
  end

  test "reports a read by MCP as by the JSON face, and keeps what is read the owner's there too" do
    body, error = mcp_call("brain_sources", { action: "report", params: { source_key: "slack-padaria", outcome: "sem_novidade" } }, token: mcp_token(:unattended))
    assert_not error
    assert_equal [ true, "unattended" ], [ body["ok"], Event.order(:id).last.presence ]

    body, error = mcp_call("brain_settings", { action: "source_update", params: { id: @slack.id, window: "14d" } }, token: mcp_token(:unattended))
    assert error
    assert_equal "forbidden_presence", body.dig("error", "code")
    assert_equal "2d", @slack.reload.window
  end

  test "keeps the repositories the present owner's on MCP: an unattended run refused, an agent alone sent to him" do
    folder = clone_folder("forno-site-demo")

    assert_no_difference -> { Repository.count } do
      body, error = mcp_call("brain_settings", { action: "repository_add", params: { path: folder } }, token: mcp_token(:unattended))
      assert error
      assert_equal "forbidden_presence", body.dig("error", "code")

      body, = mcp_call("brain_settings", { action: "repository_add", params: { path: folder } }, token: mcp_token(:write))
      assert_equal "gate_required", body.dig("error", "code")
    end

    repository = acting_as(:owner) { Repository.add(path: folder) }
    assert_no_difference -> { Repository.count } do
      body, = mcp_call("brain_settings", { action: "repository_remove", params: { id: repository.id } }, token: mcp_token(:unattended))
      assert_equal "forbidden_presence", body.dig("error", "code")
    end
  end

  # -- sources.repos_fetch ---------------------------------------------------------------------------------------------

  test "fetches the repositories for Auto-sync and an agent, by MCP too, and refuses a token that only reads" do
    with_followed_repository do |folder|
      as_token("auto-sync") { post_json sources_repository_fetches_path, {} }

      assert_response :success
      reading = response.parsed_body.dig("data", "repositories").sole
      assert_equal [ "forno-site-demo", "novidades", true ], reading.values_at("name", "outcome", "full")
      assert_equal "1 repositório buscado: 1 com novidades, 0 sem novidade, 0 com falha.", response.parsed_body["summary"]
      assert_equal [ "unattended", "git_repos" ], Event.where(action: "repository_fetched").sole.then { [ it.presence, it.actor_name ] }
      assert_not_includes response.body, folder, "the answer names the repository, never its folder (L-07)"

      body, error = mcp_call("brain_sources", { action: "repos_fetch", params: {} }, token: mcp_token(:write))
      assert_not error
      assert_equal "sem_novidade", body.dig("data", "repositories", 0, "outcome")

      %w[ agente agente-relay ].each do |token|
        as_token(token) { post_json sources_repository_fetches_path, {} }
        assert_response :success, token
        assert_equal "sem_novidade", response.parsed_body.dig("data", "repositories", 0, "outcome"), token
      end

      get dev_session_path
      post "#{sources_repository_fetches_path}.json", params: {}.to_json, headers: { "Content-Type" => "application/json" }
      assert_response :success
      assert_equal "sem_novidade", response.parsed_body.dig("data", "repositories", 0, "outcome")

      assert_no_difference -> { Event.count } do
        as_token("leitura") { post_json sources_repository_fetches_path, {} }
      end
      assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    end
  end

  test "refuses the fetch while git_repos is off, and fetches nothing" do
    with_followed_repository(on: false) do
      assert_no_difference -> { Event.count } do
        as_token("agente") { post_json sources_repository_fetches_path, {} }
      end

      assert_response :unprocessable_content
      assert_equal "repository_fetched: a extensão git_repos está desligada: nenhum repositório se busca", response.parsed_body.dig("error", "message")
    end
  end

  private
    # The read tools the list answers this token, for the source with none of its own and for the one with the owner's.
    def tools_given(token)
      body, error = mcp_call("brain_sources", { action: "list", params: {} }, token:)
      assert_not error, body.inspect
      body.dig("data", "sources").index_by { it["key"] }.values_at("caixa-da-padaria", "slack-padaria").pluck("read_tools")
    end

    # A repository on Repositórios, a real clone of a bare remote, in a home of its own; git_repos on unless `on` is false.
    def with_followed_repository(on: true)
      before, ENV["HOME"] = ENV["HOME"], File.realpath(Dir.mktmpdir("casa-demo"))
      folder = File.join(ENV["HOME"], "Github", "forno-site-demo")
      remote_with_clone(folder)
      acting_as(:owner) do
        Extension.turn_on("git_repos") if on
        Repository.add(path: folder)
      end
      yield folder
    ensure
      ENV["HOME"] = before
    end

    def as_token(name, &)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        @token = name
        yield
      end
    end

    def get_json(path, **query)
      get "#{path}.json", params: query, headers: { "Authorization" => "Bearer #{@token}" }
    end

    def post_json(path, body)
      post "#{path}.json", params: body.to_json, headers: { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    end
end

require "test_helper"

# Configurações › Agentes as the owner's pick C (F-09, U4, spec/07 §6, P4-08c): the agents in a list with what detection
# found, one in the detail with Conectar, Testar agora, Desconectar, its live job, its scopes and its config folder, and
# "Outro agente…". Every write is the owner's in his own session; an agent's token, relaying him or not, is refused
# before anything is read or written. The home is a fake one (FakeHarnessMachine), never this computer's.
class AgentConnectionsTest < ActionDispatch::IntegrationTest
  include ConnectedAgent, DiskFixtures

  # Brain's address, as a registration names it: loopback, with its port written out (Registration::Server).
  setup do
    @machine = @harness_machine.install_cli.install("codex")
    host! "127.0.0.1:3000"
    get dev_session_path
  end

  test "refuses to register an address with no port, before it starts anything" do
    host! "127.0.0.1"
    post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" } }

    assert_equal I18n.t("harnesses.refusals.server"), flash[:alert]
    assert_equal 0, Run.where(kind: Harness::Connectable::RUN_KINDS).count
  end

  test "lists the agents with what detection found, highlighting and choosing none, and the connected one first" do
    get settings_agents_path

    assert_response :success
    assert_select "li#agent_claude-code[data-state=connected]", text: /Claude Code/
    assert_select "li#agent_codex[data-state=detected]", text: /encontrado · conectar/
    assert_select "li#agent_cursor[data-state=absent]", text: /não instalado/
    assert_select "li#agent_other a[href=?]", settings_agents_path(agente: "outro"), text: "Outro agente…"
    assert_select "[data-agent-detail=claude-code]"
    assert_select "li#agent_claude-code a.menu-active[aria-current=page]"
    assert_no_broken_text
  end

  test "shows Conectar on an agent found here, with reading always, relaying on and writing off" do
    get settings_agents_path(agente: "codex")

    assert_select "[data-agent-detail=codex][data-state=detected]" do
      assert_select "form#agent_connect[action=?] button[data-command=agent-connect][aria-keyshortcuts=o]", settings_agent_connection_path("codex"), text: "Conectar"
      assert_select "input[type=checkbox][form=agent_connect][name='connection[relay]'][checked]"
      assert_select "input[type=checkbox][form=agent_connect][name='connection[write]']:not([checked])"
      assert_select "form#agent_config_folder[action=?] input[name='config_folder[path]']", settings_agent_config_folder_path("codex")
      assert_select "button[data-command=agent-test], button[data-command=agent-disconnect]", count: 0
    end
  end

  test "shows an agent that is not on this machine with Conectar off, and Cursor with no config folder" do
    get settings_agents_path(agente: "cursor")

    assert_select "[data-agent-detail=cursor][data-state=absent]" do
      assert_select "button[disabled]", text: "Conectar"
      assert_select "[data-command=agent-connect]", count: 0
      assert_select "#agent_config_folder", count: 0
    end
  end

  test "says whether Conectar installs the recall hook, per agent, and when a connected agent has yet to get it, in plain words with no command or path" do
    # The fixtures' Claude Code holds Conectar's flags from before the hook (P5-06): Agentes says it has none yet,
    # and Saúde reads it as drift, until Conectar runs again.
    get settings_agents_path(agente: "claude-code")
    assert_select "[data-agent-detail=claude-code][data-state=connected] [data-agent-hook=missing]", text: /conectado antes de o Brain instalar o lembrete automático/
    assert_select "[data-agent-hook=missing]", text: /Desconectar e depois Conectar/
    assert_includes harnesses(:claude_code).drift, :hook_missing

    @machine.install("claude-code")
    post settings_agent_connection_path("claude-code"), params: { connection: { relay: "1", write: "0" } }
    perform_enqueued_jobs
    assert harnesses(:claude_code).reload.hook_installed?, "a Conectar again installs the hook and records it"
    assert_not_includes harnesses(:claude_code).drift, :hook_missing
    get settings_agents_path(agente: "claude-code")
    assert_select "[data-agent-detail=claude-code]", text: /Ao conectar, o Brain instala o lembrete automático/
    assert_select "[data-agent-hook=missing]", count: 0

    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-detail=codex]", text: /Este agente ainda não recebe o lembrete automático/

    get settings_agents_path(agente: "outro")
    assert_select "[data-agent-detail=outro]", text: /ainda não recebe o lembrete automático/
    assert_no_broken_text
  end

  test "connects an agent as a live job the detail follows, then tests it and disconnects it" do
    post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" } }

    assert_redirected_to settings_agents_path(agente: "codex")
    assert_equal I18n.t("configurations.agent_connections.create.started", agent: "Codex"), flash[:notice]
    run = Run.find_by!(kind: "harness_connect")
    assert_equal [ %w[ read relay ], "http://127.0.0.1:3000" ], run.arguments.values_at("scopes", "url")

    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-detail=codex][data-state=running] #run_#{run.id}"
    assert_select "[data-command=agent-connect], [data-command=agent-test], [data-command=agent-disconnect]", count: 0

    perform_enqueued_jobs
    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-detail=codex][data-state=connected]" do
      assert_select "[data-agent-status]", text: /testado em/
      assert_select "#run_#{run.id} li.step-success", count: 6
      assert_select "[data-agent-scopes] [data-scope=relay] button[role=switch][aria-checked=true][data-command=agent-scope]"
      assert_select "[data-agent-scopes] [data-scope=write] button[role=switch][aria-checked=false]"
      assert_select "button[data-command=agent-test][aria-keyshortcuts=p]"
      assert_select "form[data-turbo-confirm] button[data-command=agent-disconnect][aria-keyshortcuts=d]"
    end
    assert_select "li#agent_codex[data-state=connected]"

    post settings_agent_probe_path("codex")
    assert_redirected_to settings_agents_path(agente: "codex")
    perform_enqueued_jobs
    assert Run.find_by!(kind: "harness_test").succeeded?

    delete settings_agent_connection_path("codex")
    assert_redirected_to settings_agents_path(agente: "codex")
    assert_equal I18n.t("configurations.agent_connections.destroy.done", agent: "Codex"), flash[:notice]
    assert_not Harness.find_by!(slug: "codex").connected?
    assert_not File.exist?(File.join(@machine.root, ".config/brain/agents/codex.token"))

    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-detail=codex][data-state=detected]"
    assert_select "#run_#{run.id}", count: 0, message: "a job from before Desconectar is history"
  end

  test "turns writing on for a connected agent with its switch, by a new token" do
    post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" } }
    perform_enqueued_jobs
    get settings_agents_path(agente: "codex")
    form = css_select("[data-scope=write] form").sole
    params = css_select("[data-scope=write] form input[type=hidden]").to_h { [ it["name"], it["value"] ] }.except("authenticity_token", "_method")

    patch form["action"], params: params.merge(admin: "1")

    assert_redirected_to settings_agents_path(agente: "codex")
    assert_equal I18n.t("configurations.agent_scopes.update.done", agent: "Codex"), flash[:notice]
    assert_equal %w[ read relay write ], Harness.find_by!(slug: "codex").access_tokens.active.sole.scopes
  end

  test "revokes the token on Desconectar even when the agent's config will not let go, and says what stayed" do
    post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" } }
    perform_enqueued_jobs
    # The owner's dotfiles now link the config in: Brain never writes through a link.
    config = File.join(@machine.root, ".codex/config.toml")
    File.rename(config, "#{config}.dotfiles")
    File.symlink("#{config}.dotfiles", config)

    delete settings_agent_connection_path("codex")

    assert_redirected_to settings_agents_path(agente: "codex")
    assert_match "Token do Codex revogado", flash[:alert]
    assert_not_includes flash[:alert], @machine.root
    assert Harness.find_by!(slug: "codex").access_tokens.all?(&:revoked?)
    get settings_agents_path(agente: "codex")
    assert_select "button[data-command=agent-disconnect]", 1, "Desconectar stays, for once the file is fixed"
    assert_select "[data-agent-detail=codex][data-state=leftover]" do
      assert_select "[data-agent-status]", text: /token revogado/
      assert_select "[data-command=agent-test], [data-command=agent-scope]", count: 0
    end
    assert_select "li#agent_codex[data-state=leftover]", text: /algo ficou/
  end

  test "draws no scope switches on an agent whose Conectar stopped before it was connected" do
    FileUtils.rm_f(@machine.command)
    post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" } }
    perform_enqueued_jobs

    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-detail=codex][data-state=failed]" do
      assert_select "button[data-command=agent-disconnect]"
      assert_select "[data-agent-scopes], [data-command=agent-scope]", count: 0
    end
  end

  test "gives writing only when the owner ticks it, and nothing beyond the three scopes" do
    post settings_agent_connection_path("codex"), params: { connection: { relay: "0", write: "1", admin: "1" }, scopes: %w[ admin ] }

    assert_equal %w[ read write ], Run.find_by!(kind: "harness_connect").arguments["scopes"]
  end

  test "says why nothing was written in plain words, never the path, and keeps the owner on the agent" do
    post settings_agent_probe_path("codex")
    assert_redirected_to settings_agents_path(agente: "codex")
    assert_equal I18n.t("harnesses.refusals.not_connected", agent: "Codex"), flash[:alert]

    [ "~/nao-existe", "/etc", "~/pasta nova" ].each do |path|
      patch settings_agent_config_folder_path("codex"), params: { config_folder: { path: } }
      assert_redirected_to settings_agents_path(agente: "codex")
      assert_not_includes flash[:alert], path
      assert_not_includes flash[:alert], @machine.root
    end
    assert_not Harness.exists?(slug: "codex")
  end

  test "keeps a config folder for an agent, and gives it back to the default account" do
    FileUtils.mkdir_p(File.join(@machine.root, "codex-trabalho"))

    patch settings_agent_config_folder_path("codex"), params: { config_folder: { path: "~/codex-trabalho" } }
    assert_equal I18n.t("configurations.agent_config_folders.update.saved", agent: "Codex"), flash[:notice]
    assert_equal File.join(@machine.root, "codex-trabalho"), Harness.find_by!(slug: "codex").config_dir

    get settings_agents_path(agente: "codex")
    assert_select "#agent_config_folder input[name='config_folder[path]'][value=?]", File.join(@machine.root, "codex-trabalho")

    patch settings_agent_config_folder_path("codex"), params: { config_folder: { path: "" } }
    assert_equal I18n.t("configurations.agent_config_folders.update.default", agent: "Codex"), flash[:notice]
    assert_equal "", Harness.find_by!(slug: "codex").config_dir
  end

  test "gives another agent the MCP address and a token made for it alone, shown once in its card" do
    get settings_agents_path(agente: "outro")

    assert_select "[data-agent-detail=outro]" do
      assert_select "input[data-mcp-address][value=?]", "http://127.0.0.1:3000/mcp"
      assert_select "form#other_agent_form[action=?]", settings_agents_access_tokens_path
    end
    assert_select "#access_token_form", count: 1

    post settings_agents_access_tokens_path, params: { other: "1", access_token: { name: "Agente do notebook", relay: "1", write: "0" } }, as: :turbo_stream

    issued = AccessToken.sole
    assert_equal [ "Agente do notebook", %w[ read relay ], nil ], [ issued.name, issued.scopes, issued.harness ]
    assert_select "turbo-stream[action=update][target=other_issued_token]"
    assert_select "[data-issued-token='Agente do notebook'] input[type=password]"
    assert_select "turbo-stream[target=issued_token]", count: 0
    assert_select "turbo-stream[target=access_token_form]", count: 0

    post settings_agents_access_tokens_path, params: { other: "1", access_token: { name: "", relay: "1", write: "0" } }, as: :turbo_stream
    assert_response :unprocessable_content
    assert_select "turbo-stream[target=other_issued_token]"
    assert_select "[role=alert]", text: /Nome/
  end

  test "refuses every agent token on Conectar, Desconectar, Testar agora and the config folder, relaying or not, writing nothing" do
    reset!
    relay = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }
    run = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync", expires_at: 1.hour.from_now) }

    [ relay, run ].each do |access_token|
      [ [ :post, settings_agent_connection_path("codex"), { connection: { relay: "1", write: "1" } } ], [ :delete, settings_agent_connection_path("claude-code"), {} ],
        [ :post, settings_agent_probe_path("claude-code"), {} ], [ :patch, settings_agent_config_folder_path("codex"), { config_folder: { path: "" } } ],
        [ :patch, settings_agent_scopes_path("claude-code"), { scopes: { relay: "1", write: "1" } } ] ].each do |verb, path, body|
        process verb, "#{path}.json", params: body.merge(quote: "pode conectar").to_json,
          headers: { "Authorization" => "Bearer #{access_token.token}", "Content-Type" => "application/json" }

        assert_response :forbidden, "#{verb} #{path} with #{access_token.name}"
        assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
      end
    end
    assert_equal 0, Run.where(kind: Harness::Connectable::RUN_KINDS).count
    assert_equal 2, AccessToken.count
    assert harnesses(:claude_code).reload.connected?
    assert_equal [ "claude-code" ], Harness.pluck(:slug)
  end

  test "asks for the owner's session on every write" do
    reset!
    post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" } }
    assert_response :unauthorized
    assert_equal 0, Run.where(kind: Harness::Connectable::RUN_KINDS).count
  end

  # -- Two Brains on one computer, and what he changed by hand ---------------------------------------------------------

  test "leaves another Brain's connection as it is, revokes this one's token, and says both" do
    harness = connect_agent("codex")
    another_brain_connects "codex"
    rules = File.join(@machine.root, ".config/brain/agents/codex.rules")
    File.write(rules, "Read\n")
    before = @machine.tree

    delete settings_agent_connection_path("codex")

    assert_equal before, @machine.tree
    assert_empty harness.access_tokens.active
    assert_not harness.reload.connected?
    assert_equal "another", harness.events.find_by!(action: "harness_disconnected").particulars["kept"]
    assert_match(/Codex desconectado deste Brain.*token dele aqui foi revogado.*ficaram como estavam.*outro Brain/, flash[:alert])
    assert_nil flash[:notice]
  end

  test "says so too when what he undoes is the Conectar" do
    harness = connect_agent("codex")
    another_brain_connects "codex"
    before = @machine.tree

    post event_undo_path(harness.events.find_by!(action: "harness_connected"))

    assert_equal before, @machine.tree
    assert_match(/\ADesfeito: .*ficaram como estavam.*outro Brain/, flash[:alert])
  end

  test "words an undo of the scopes refused over another Brain's connection, on the page and to an agent" do
    connect_agent("codex")
    patch settings_agent_scopes_path("codex"), params: { scopes: { relay: "1", write: "1" } }
    another_brain_connects "codex"
    before, event = @machine.tree, Event.where(action: "harness_scopes_changed").sole

    post event_undo_path(event)
    assert_response :see_other
    assert_includes flash[:alert], I18n.t("harnesses.refusals.of_another")

    post event_undo_path(event, format: :json)
    assert_response :unprocessable_content
    assert_equal I18n.t("harnesses.refusals.of_another"), response.parsed_body.dig("error", "message")
    assert_equal before, @machine.tree
  end

  test "goes back to Conectar when nothing was installed and the token's file cannot be read" do
    File.symlink(File.join(@machine.root, "meu"), link = Harness::TokenFile.new(slug: "codex", home: @machine.home).path.tap { FileUtils.mkdir_p(File.dirname(it)) })
    post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" } }
    assert_redirected_to settings_agents_path(agente: "codex")
    assert_match(/\AConectando o Codex/, flash[:notice], "the job says what it met")
    perform_enqueued_jobs

    delete settings_agent_connection_path("codex")

    harness = Harness.find_by!(slug: "codex")
    assert_equal [ false, false, false ], harness.values_at(:mcp_registered, :skill_installed, :hook_installed)
    assert_equal "unread", harness.events.find_by!(action: "harness_disconnected").particulars["kept"]
    assert_equal "Codex desconectado, token revogado, nada mais liberado. #{I18n.t("harnesses.refusals.token_unread")}", flash[:alert]
    get settings_agents_path(agente: "codex")
    assert_select "[data-command=agent-connect]"
    assert File.symlink?(link)
  end

  test "says that Conectar took the agent from another Brain, and only then" do
    another_brain_connects "codex"
    @machine.install("cursor")
    said = %w[ codex cursor ].map do |kind|
      post settings_agent_connection_path(kind), params: { connection: { relay: "1", write: "0" } }
      flash[:notice]
    end

    assert_match(/registro de outro Brain deste computador/, said.first)
    assert_no_match(/outro Brain/, said.last)
    perform_enqueued_jobs
    assert Harness.find_by!(slug: "codex").connected?
  end

  test "tells what he had changed by hand and went with the rest" do
    connect_agent
    edit_json(".claude.json") { it["mcpServers"]["brain3"]["env"] = { "FORNO" => "2" } }
    edit_json(".claude/settings.json") { it["hooks"].values.first.first["hooks"].first["timeout"] = 30 }

    delete settings_agent_connection_path("claude-code")

    assert_equal [ I18n.t("configurations.agent_connections.destroy.done", agent: "Claude Code"),
      "Saiu também o que não estava como esta versão do Brain grava, com o que você tenha mudado ali: o registro do Brain e o que o agente roda a cada mensagem." ].join(" "), flash[:notice]
    assert_nil flash[:alert], "nothing is left for him to do"
    assert_nil harnesses(:claude_code).events.where(action: "harness_disconnected").last.particulars["kept"]
  end

  test "keeps the skill he changed and the entry he made his own, and never says that they went" do
    connect_agent
    skill = Dir.glob(File.join(@machine.root, ".claude/skills/brain3/**/SKILL.md")).first
    File.write(skill, "minhas palavras")
    edit_json(".claude.json") { it["mcpServers"]["brain3"] = { "command" => "/bin/forno" } }

    delete settings_agent_connection_path("claude-code")

    assert_equal "minhas palavras", File.read(skill)
    assert_equal "/bin/forno", JSON.parse(File.read(File.join(@machine.root, ".claude.json"))).dig("mcpServers", "brain3", "command")
    assert_equal %w[ yours_left skill_changed own_server ].map { I18n.t(it, scope: "configurations.agent_connections.destroy", agent: "Claude Code") }.join(" "), flash[:alert]
    assert_equal "yours", harnesses(:claude_code).events.where(action: "harness_disconnected").last.particulars["kept"]
    assert_not harnesses(:claude_code).reload.connected?, "what stayed is his: there is nothing to press again"
  end

  test "names in Atividade what would not go, though something of his stayed too" do
    harness = connect_agent
    File.write(Dir.glob(File.join(@machine.root, ".claude/skills/brain3/**/SKILL.md")).first, "minhas palavras")
    File.write(File.join(@machine.root, ".claude.json"), "{ esquecido,")
    delete settings_agent_connection_path("claude-code")
    assert_equal "server", harness.events.where(action: "harness_disconnected").last.particulars["kept"]
    assert_includes flash[:alert], I18n.t("configurations.agent_connections.destroy.skill_changed")
  end

  test "says after an undo of Conectar too that what he had changed stayed" do
    harness = connect_agent
    File.write(Dir.glob(File.join(@machine.root, ".claude/skills/brain3/**/SKILL.md")).first, "minhas palavras")

    post event_undo_path(harness.events.where(action: "harness_connected").last)
    assert_match(/\ADesfeito: .* #{Regexp.escape(I18n.t("configurations.agent_connections.his_left"))}\z/, flash[:notice])
  end

  private
    def edit_json(relative)
      path = File.join(@machine.root, relative)
      File.write(path, JSON.pretty_generate(JSON.parse(File.read(path)).tap { yield it }))
    end

    # The files have one path for every Brain of the computer, and only the token in its file says whose they are.
    def another_brain_connects(kind)
      Harness::TokenFile.new(slug: kind, home: @machine.home).write("token-do-outro-brain-da-padaria-demo") # secret-scan: allow
    end
end

require "test_helper"
require "open3"
require "puma"

# The `brain` CLI end to end (spec/03 §4, F-02, F-06, P4-02): the real script, as a child process with a home of its own
# and only the standard library, against the app on a random port. Every command comes from the catalog; the output
# is the envelope, a person's view without control sequences, or the data alone; the exit code follows `error.code`;
# and the token comes from the config (0600), a private file, stdin or BRAIN_TOKEN, never the command line, and is never
# printed, whatever happens.
class BrainCommandsTest < ActiveSupport::TestCase
  setup :let_agents_bring_all

  CLI = Rails.root.join("bin/brain").to_s
  # An agent's fact needs its provenance (C-05).
  PROV = [ "--prov", "declarado", "--source", "conversa com marina-demo" ].freeze

  setup do
    @home = Dir.mktmpdir("brain-cli-home")
    @requests = Queue.new
    @printed = []
    @tokens = []
    @token = issue(scopes: %w[ read write relay ])
  end

  teardown do
    @printed.product(@tokens).each { |printed, token| assert_not_includes printed, token, "the CLI printed a token" }
    FileUtils.rm_rf(@home)
  end

  test "runs a catalog command with the token from a config only its owner reads, and prints the envelope" do
    with_server do |url|
      save_config(url:, token: @token)

      status, out, err = brain("actions", "open", "Separar o fermento natural", "--due", "sex", "--due-reason", "a massa leva dois dias", "--priority", "alta", *PROV)

      assert status.success?, out + err
      envelope = JSON.parse(out)
      assert_equal true, envelope["ok"]
      task = Task.find_by!(code: envelope.dig("data", "task", "code"))
      assert_equal [ "Separar o fermento natural", "alta" ], [ task.title, task.priority ]
      assert_equal "Tarefa #{task.code} criada.", envelope["summary"]

      status, out, err = brain("actions", "update", task.code, "--title", "Separar\e[8m o fermento\u2028escondido", "--md", *PROV)
      assert status.success?, out + err
      assert_includes out, "- title: Separar o fermentoescondido"
      assert_no_match(/[\e\u2028]/, out)
    end
  end

  # Limites dos agentes (D-14, P4-16), as the switches start.
  test "refuses a yes of his whose switch is off, takes one whose switch is on, and does alone what needs none" do
    Preference.current.update!(export_defaults: {})

    with_server do |url|
      save_config(url:, token: @token)
      status, out, err = brain("plan", "remove_goal", "GOAL-93", "--reason", "não faz mais falta", "--quote", "ok")
      assert_refusal "forbidden_presence", 4, [ status, out, err ]
      assert_equal "plan_remove", JSON.parse(out).dig("error", "limit")
      assert Goal.exists?(code: "GOAL-93")

      status, out, err = brain("actions", "reopen", "TASK-0906", "--quote", "pode reabrir")
      assert status.success?, out + err

      told = [ "deliveries", "record", "Fornada de sábado vendida", "--quote", "pode registrar" ]
      assert_refusal "validation", 4, brain(*told)
      status, out, err = brain(*told, "--prov", "observado", "--source", "SRC-0001")
      assert status.success?, out + err
      assert_equal [ "observado", "SRC-0001", nil ], Event.where(action: "win_recorded").last.then { [ it.prov, it.source, it.quote ] }
    end
  end

  test "says in the summary that Brain could not ask the memory, never Não consta" do
    extensions(:hindsight).update!(enabled: true)
    stub_request(:post, %r{/banks/brain/memories/recall\z}).to_timeout

    with_server do |url|
      status, out, err = brain("memory", "recall", "forno a lenha conferido às 5h?", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })

      assert status.success?, out + err
      assert_equal [ I18n.t("memory.recall.unreached"), "unavailable" ], JSON.parse(out).then { [ it["summary"], it.dig("data", "legs", "memory") ] }
    end
  end

  test "says in the terminal whom no record is of, and that a question could not be read" do
    with_server do |url|
      { "quais as pendências do caio-demo e do contador?" => "Não encontrei nos registros: contador.", "o que eu não preciso fazer hoje?" => I18n.t("memory.recall.unread") }.each do |asked, said|
        status, out, err = brain("memory", "recall", asked, "--md", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })
        assert status.success?, out + err
        assert_includes out.lines.first, said
      end
    end
  end

  test "prints a person's view with --md, every control sequence stripped from Brain's text" do
    with_server do |url|
      CommandProbeStore.create(title: "\e]0;janela trocada\a\e[31mAlerta\e[0m de forno", note: "linha\u2028falsa\u0085 e \u009B31m fim", via: "seed")

      status, out, err = brain("probes", "list", "--md", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })

      assert status.success?, err
      assert_includes out, "Alerta de forno — linhafalsa e 31m fim"
      assert_no_match(/[\e\u0080-\u009F\u2028\u2029]/, out)
      assert_match(/^- \*\*PROBE-0001\*\* /, out)
    end
  end

  # P4-13d: what a source reads is the owner's text, which a terminal shows and never obeys.
  test "takes and prints what a source reads, with nothing in it the terminal would run" do
    turn_on "slack"
    with_server do |url|
      save_config(url:, token: @token)
      status, out, err = brain("settings", "source_add", "--kind", "slack", "--name", "socios", "--target", "canal “sócios”\u2028\"obra\" \e[31m$(ls)", "--quote", "lê o canal dos sócios")
      assert status.success?, out + err
      assert_equal "canal “sócios” \"obra\" $(ls)", Source.sole.target

      Source.sole.update_columns(target: "canal\e]0;x\a\u2028sócios")
      [ [], [ "--md" ] ].each do |view|
        status, out, err = brain("sources", "list", *view)
        assert status.success?, err
        assert_match(/target.*canal/, out)
        assert_no_match(/[\e\a\u2028]/, out)
      end
    end
  end

  test "prints only the data with --quiet, and JSON that leaves no raw control for the terminal" do
    with_server do |url|
      CommandProbeStore.create(title: "Forno\u2028quente\e[2J", via: "seed")

      status, out, err = brain("probes", "list", "--quiet", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })

      assert status.success?, err
      data = JSON.parse(out)
      assert_equal "Forno\u2028quente\e[2J", data["items"].last["title"]
      assert_no_match(/[\e\u2028]/, out)
      assert_not data.key?("ok")
    end
  end

  test "reads the egress register, a door run by its digest and never its content" do
    with_server do |url|
      approval = Current.set(presence: "owner", via: "ui") { Approval.grant(tasks(:forno), via: "ui", payload: "conteúdo aprovado") }
      Current.set(presence: "owner") do
        EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: approval.payload_digest, harness: harnesses(:claude_code), tools: [], approval:, bytes_out: 421)
      end

      status, out, err = brain("settings", "egress", "--quiet", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })

      assert status.success?, err
      row = JSON.parse(out)["entries"].first
      assert_equal [ "docs", 421, approval.payload_digest, approval.id ], row.values_at("door", "bytes_out", "digest", "approval")
      assert_not_includes out, "conteúdo aprovado"
    end
  end

  test "shows the call --dry-run would make, and sends nothing but the catalog's read" do
    with_server do |url|
      save_config(url:, token: @token)

      assert_no_difference -> { Task.count } do
        status, out, err = brain("actions", "open", "Conferir o forno", "--people", "marina-demo", "--people", "heitor-demo", "--quote", "pode abrir", "--dry-run")

        assert status.success?, err
        data = JSON.parse(out)["data"]
        assert_equal [ "actions.open", "POST", "/tarefas", "pode abrir" ], data.values_at("command", "method", "path", "quote")
        assert_equal({ "title" => "Conferir o forno", "people" => %w[ marina-demo heitor-demo ] }, data["params"])
      end
      assert_equal [ "GET /commands.json" ], requests
    end
  end

  test "prints the catalog with commands --json, and each command once with --md" do
    with_server do |url|
      save_config(url:, token: @token)

      status, out, err = brain("commands", "--json")
      assert status.success?, err
      assert_equal Brain::Commands::Catalog.entries.map(&:name), JSON.parse(out).dig("data", "commands").map { it["name"] }

      status, out, _err = brain("commands", "--md")
      assert status.success?
      assert_match(/^- \*\*actions\.open\*\* Abre uma tarefa/, out)
    end
  end

  test "describes an area for an agent with --help --agent: flags, who may call, an example that works" do
    with_server do |url|
      save_config(url:, token: @token)

      status, out, err = brain("actions", "--help", "--agent")

      assert status.success?, err
      assert_includes out, "actions.open — Abre uma tarefa"
      assert_includes out, "uso: brain actions open <title> [--parametro valor …]"
      assert_includes out, "[--priority normal|alta|baixa]"
      assert_includes out, "presença owner: allowed, relay: allowed, agent: allowed, unattended: allowed"
      assert_includes out, "exemplo: brain actions open 'Ligar para a farinheira' --list mine"
      assert_not_includes out, "forms.preview"

      status, out, _err = brain("actions", "--help")
      assert status.success?
      assert_includes out, "brain actions update <id> [--parametro valor …]"

      status, out, _err = brain("actions", "open", "Conferir o forno", "--help")
      assert status.success?
      assert_includes out, "brain actions open <title>"
      assert_not_includes out, "actions update"

      assert_refusal "usage", 1, brain("tarefas", "--help")
      assert_refusal "usage", 1, brain("probes", "list", "--agent")
    end
  end

  test "prints its own usage and version without asking Brain anything" do
    with_server do |url|
      status, out, _err = brain("--help", env: { "BRAIN_URL" => url })
      assert status.success?
      assert_includes out, "O token nunca vai na linha de comando"

      status, out, _err = brain("--version", env: { "BRAIN_URL" => url })
      assert status.success?
      assert_equal "brain #{Brain::Constants::VERSION}\n", out
      assert_empty requests
    end
  end

  # spec/03 §2: the exit code follows `error.code`, as Brain sent it.
  test "exits with the code of each refusal Brain gives" do
    with_server do |url|
      env = { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token }

      assert_refusal "usage", 1, brain("actions", "open", "Pão", "--list", "nenhuma", env:)
      assert_refusal "not_found", 3, brain("actions", "update", "TASK-9999", "--title", "x", env:)
      assert_refusal "duplicate_suspected", 2, brain("actions", "open", tasks(:forno).title, *PROV, env:)
      assert_refusal "validation", 4, brain("actions", "open", "Pão sem fonte", env:)
      assert_refusal "validation", 4, brain("people", "add", people(:marina_demo).name, *PROV, env:)
      assert_refusal "forbidden_presence", 4, brain("actions", "open", "Pão", env: env.merge("BRAIN_TOKEN" => issue(scopes: %w[ read ])))
    end
  end

  test "names a refusal's code and message on stderr with --md, and only the message with --quiet" do
    with_server do |url|
      env = { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token }

      status, out, err = brain("actions", "update", "TASK-9999", "--title", "x", "--md", env:)
      assert_equal [ 3, "" ], [ status.exitstatus, out ]
      assert_includes err, "Erro (not_found): não consta"

      status, out, err = brain("actions", "update", "TASK-9999", "--title", "x", "--quiet", env:)
      assert_equal [ 3, "", "não consta\n" ], [ status.exitstatus, out, err ]
    end
  end

  test "exits 5 when there is no token, asking Brain nothing, or Brain does not take it, unknown or revoked" do
    with_server do |url|
      assert_refusal "unauthorized", 5, brain("probes", "list", env: { "BRAIN_URL" => url })
      assert_refusal "unauthorized", 5, brain("probes", "list", "--dry-run", env: { "BRAIN_URL" => url })
      assert_empty requests
      assert_refusal "unauthorized", 5, brain("probes", "list", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => "nao-existe" })

      revoked = AccessToken.authenticate(@token)
      status, out, _err = brain("actions", "open", "Pão", "--dry-run", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })
      assert status.success?, out
      acting_as(:owner) { revoked.revoke }

      assert_refusal "unauthorized", 5, brain("actions", "open", "Pão", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })
    end
  end

  test "exits 6 when Brain is not there, naming the address's origin and nothing else" do
    port = TCPServer.open("127.0.0.1", 0) { it.addr[1] }

    status, out, _err = brain("probes", "list", env: { "BRAIN_URL" => "http://127.0.0.1:#{port}/caminho-privado", "BRAIN_TOKEN" => @token })

    assert_refusal "unreachable", 6, [ status, out, "" ]
    message = JSON.parse(out).dig("error", "message")
    assert_includes message, "http://127.0.0.1:#{port} "
    assert_not_includes message, "caminho-privado"
  end

  test "reaches a Brain at an IPv6 loopback address" do
    skip "this machine has no IPv6 loopback" unless ipv6_loopback?

    with_server(host: "::1") do |url|
      status, out, err = brain("probes", "list", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })

      assert status.success?, out + err
      assert_equal true, JSON.parse(out)["ok"]
    end
  end

  test "never prints an answer that is not the envelope, which may echo the request and its token" do
    { 500 => [ "unexpected", 7 ], 422 => [ "unauthorized", 5 ], 200 => [ "unexpected", 7 ] }.each do |status, (code, exit_code)|
      with_echoing_server(status) do |url|
        result = brain("probes", "list", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })

        assert_refusal code, exit_code, result
        assert_not_includes result[1] + result[2], "HTTP_AUTHORIZATION"
      end
    end
  end

  test "refuses a secret on the command line before anything is read or sent, without printing it" do
    with_server do |url|
      save_config(url:, token: @token)

      [ [ "--token", "segredo-na-linha" ], [ "--token=segredo-na-linha" ], [ "--api-key", "segredo-na-linha" ],
        [ "--password=segredo-na-linha" ], [ "--secret", "segredo-na-linha" ], [ "--key=segredo-na-linha" ] ].each do |flag|
        status, out, err = brain("probes", "list", *flag)

        assert_refusal "usage", 1, [ status, out, err ]
        assert_not_includes out + err, "segredo-na-linha"
        assert_includes JSON.parse(out).dig("error", "message"), "nunca vai na linha de comando"
      end
      assert_empty requests
    end
  end

  test "refuses a config others may read, and sends its token nowhere" do
    with_server do |url|
      save_config(url:, token: @token, mode: 0o644)

      status, out, err = brain("probes", "list")

      assert_refusal "insecure_credentials", 5, [ status, out, err ]
      assert_includes JSON.parse(out).dig("error", "message"), "0644"
      assert_empty requests
    end
  end

  # P5-12's review: one line piped to a command with two keys replaced the LLM's with the embeddings', with ok:true.
  test "gives a piped key only to the secret it names, and with no name leaves every key as it was" do
    extensions(:hindsight).update!(enabled: true)
    acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { llm: { provider: "anthropic", key: "chave-llm-demo-0101" } }) } # secret-scan: allow
    env = { "BRAIN_TOKEN" => @token }
    keys = -> { Credential.where("key LIKE 'memory.%'").order(:key).map { [ it.key, it.value ] } }

    with_server do |url|
      env["BRAIN_URL"] = url
      set = ->(mode, stdin) { brain("memory", "mode-set", mode, "--embeddings-provider", "openai", "--quote", "pode trocar", env:, stdin:) }

      %w[ full embed ].each do |mode|
        refused = set.call(mode, "chave-vetores-demo-0102\n")
        assert_refusal "usage", 1, refused
        assert_not_includes refused.drop(1).join, "chave-vetores-demo-0102"
      end
      assert_equal [ [ "memory.llm", "chave-llm-demo-0101" ] ], keys.call
      assert_equal [ "full", "local" ], MemorySetup.current.then { [ it.mode, it.provider_of("embeddings") ] }
      assert_empty Run.where(kind: "memory_apply")

      status, out, err = set.call("full", "embeddings_secret=chave-vetores-demo-0102\n")
      assert status.success?, out + err
      assert_not_includes out + err, "chave-vetores-demo-0102"
      assert_equal [ [ "memory.embeddings", "chave-vetores-demo-0102" ], [ "memory.llm", "chave-llm-demo-0101" ] ], keys.call
      assert_equal [ "anthropic", "openai" ], MemorySetup.current.then { [ it.provider_of("llm"), it.provider_of("embeddings") ] }

      # One secret: its line is the key, as ever.
      Run.where(kind: "memory_apply").update_all(status: "cancelado")
      status, out, err = brain("settings", "credential-set", "embeddings", "--quote", "pode trocar", env:, stdin: "chave-vetores-demo-0103\n")
      assert status.success?, out + err
      assert_equal "chave-vetores-demo-0103", Credential.find_by!(key: "memory.embeddings").value
    end
  end

  test "reads the token from a file only its owner reads, or from stdin" do
    with_server do |url|
      file = File.join(@home, "token")
      File.write(file, "#{@token}\n")
      File.chmod(0o600, file)

      status, _out, err = brain("probes", "list", "--token-file", file, env: { "BRAIN_URL" => url })
      assert status.success?, err

      status, _out, err = brain("probes", "list", "--token-file", "-", env: { "BRAIN_URL" => url }, stdin: "#{@token}\n")
      assert status.success?, err

      File.chmod(0o644, file)
      assert_refusal "insecure_credentials", 5, brain("probes", "list", "--token-file", file, env: { "BRAIN_URL" => url })
    end
  end

  test "sends the config's token only to the Brain it was saved for, and never over http to another computer" do
    with_server do |url|
      save_config(url: "http://127.0.0.1:1", token: @token)
      assert_refusal "unauthorized", 5, brain("probes", "list", "--url", url)

      assert_refusal "usage", 1, brain("probes", "list", env: { "BRAIN_URL" => "http://[fd00::10]:8790", "BRAIN_TOKEN" => @token })
      assert_empty requests
    end
  end

  # Every presence a token can have (spec/03 §3): the CLI carries the owner's words for a relay token, and Brain records
  # them with how they came in (`cli`); it drops them for any other token, and an Auto-sync run's token speaks as
  # unattended.
  test "speaks with the token's presence, and carries the owner's words only for a relay token" do
    with_server do |url|
      run_token = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }.token.tap { @tokens << it }
      callers = { "relay" => @token, "agent" => issue(scopes: %w[ read write ]), "unattended" => run_token }

      callers.each do |caller, token|
        status, out, err = brain("actions", "open", "Pesar a farinha (#{caller})", "--quote", "pode abrir", *PROV, env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => token })
        assert status.success?, err

        event = Task.find_by!(code: JSON.parse(out).dig("data", "task", "code")).events.sole
        assert_equal (caller == "relay" ? [ "pode abrir", "cli" ] : [ nil, nil ]), [ event.quote, event.particulars["via"] ], caller
        assert_equal (caller == "unattended" ? "unattended" : "agent"), event.presence, caller
      end
    end
  end

  # A gated command end to end (P3-04, spec/03 §3): the agent relaying the owner passes his typed ok as the quote; an
  # agent alone is sent to the owner's gate, and the help says what a relay sends.
  test "passes the typed consent gate relaying the owner's ok, and refuses an agent alone with gate_required" do
    with_server do |url|
      agent = issue(scopes: %w[ read write ])

      assert_refusal "gate_required", 4, brain("settings", "developer-mode-on", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => agent })
      assert_refusal "gate_required", 4, brain("settings", "developer-mode-on", "--quote", "ok", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => agent })
      assert_refusal "gate_required", 4, brain("settings", "developer-mode-on", "--quote", "pode ligar", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })
      assert_not Preference.current.developer_mode

      status, out, err = brain("settings", "developer-mode-on", "--quote", "ok", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })

      assert_equal 0, status.exitstatus, out + err
      assert_equal({ "developer_mode" => true }, JSON.parse(out)["data"])
      assert Preference.current.developer_mode

      status, out, err = brain("settings", "--help", "--agent", env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })
      assert status.success?, err
      assert_includes out, "uso: brain settings developer-mode-on"
      assert_includes out, "exemplo: brain settings developer-mode-on"
      assert_includes out, "retransmitindo o dono: --quote com o ok que o dono digitou"
      assert_no_match(/brain settings developer_mode/, out, "the command's words are hyphenated, as one types them")
    end
  end

  test "keeps unicode in what it sends, as it was typed" do
    with_server do |url|
      title = "Pão de queijo ☕ fornada da manhã"

      status, out, err = brain("actions", "open", title, *PROV, env: { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token })

      assert status.success?, err
      assert_equal title, Task.find_by!(code: JSON.parse(out).dig("data", "task", "code")).title
    end
  end

  test "refuses a command the catalog does not list, and a built-in used wrong" do
    with_server do |url|
      env = { "BRAIN_URL" => url, "BRAIN_TOKEN" => @token }

      assert_refusal "usage", 1, brain("tarefas", "abrir", "x", env:)
      status, _out, err = brain("auth", "login", "--token", "x", env:)
      assert_equal 1, status.exitstatus
      @printed << err
      status, out, _err = brain("auth", "login", "--nome=Codex", env:)
      assert_equal 1, status.exitstatus
      assert_includes JSON.parse(out).dig("error", "message"), "--nome não é uma opção de auth login"
    end
  end

  # The hook P4-03's bridge plugs into: a copy of the CLI with a stand-in lib/brain/mcp_bridge.rb.
  test "hands brain mcp to the bridge library when it is there, and says so on stderr when it is incomplete" do
    with_cli_copy(<<~RUBY) do |cli|
      module Brain
        class McpBridge
          def initialize(**options) = @options = options
          def run
            $stdout.puts JSON.generate(@options.transform_values { it.respond_to?(:call) ? "callable" : it })
            0
          end
        end
      end
    RUBY
      out, err, status = Open3.capture3(isolated_env.merge("BRAIN_URL" => "http://127.0.0.1:1", "BRAIN_TOKEN" => @token), RbConfig.ruby, "--disable-gems", cli, "mcp")

      assert status.success?, err
      assert_equal({ "base_url" => "http://127.0.0.1:1", "token" => @token, "post" => "callable" }, JSON.parse(out))

      # The config's token goes to the bridge only for the Brain it was saved for, and its path never does.
      save_config(url: "http://127.0.0.1:1", token: @token)
      out, err, status = Open3.capture3(isolated_env, RbConfig.ruby, "--disable-gems", cli, "mcp")
      assert status.success?, err
      assert_equal({ "base_url" => "http://127.0.0.1:1", "token" => @token, "post" => "callable" }, JSON.parse(out))

      out, err, status = Open3.capture3(isolated_env, RbConfig.ruby, "--disable-gems", cli, "mcp", "--url", "http://127.0.0.1:2")
      assert status.success?, err
      assert_equal({ "base_url" => "http://127.0.0.1:2", "token" => nil, "post" => "callable" }, JSON.parse(out))
    end

    with_cli_copy("module Brain; module McpBridge; end; end\n") do |cli|
      out, err, status = Open3.capture3(isolated_env.merge("BRAIN_URL" => "http://127.0.0.1:1"), RbConfig.ruby, "--disable-gems", cli, "mcp")

      assert_equal [ 8, "" ], [ status.exitstatus, out ]
      assert_includes err, "ponte MCP desta instalação está incompleta"
    end
  end

  private
    def with_cli_copy(bridge)
      root = Dir.mktmpdir("brain-cli-copy")
      FileUtils.mkdir_p(File.join(root, "bin"))
      FileUtils.cp(CLI, File.join(root, "bin/brain"))
      FileUtils.mkdir_p(File.join(root, "lib"))
      FileUtils.cp_r(Rails.root.join("lib/brain").to_s, File.join(root, "lib/brain"))
      File.write(File.join(root, "lib/brain/mcp_bridge.rb"), bridge)
      yield File.join(root, "bin/brain")
    ensure
      FileUtils.rm_rf(root)
    end

    def issue(scopes:)
      acting_as(:owner) { AccessToken.issue(name: "Codex no notebook", scopes:) }.token.tap { @tokens << it }
    end

    # The CLI as an agent runs it: Ruby without gems, a home of its own, and none of the machine's Brain settings, so it
    # can never reach the installed Brain (8790) or read a real config.
    def brain(*args, env: {}, stdin: "")
      out, err, status = Open3.capture3(isolated_env.merge(env), RbConfig.ruby, "--disable-gems", CLI, *args, stdin_data: stdin)
      @printed << out << err
      [ status, out, err ]
    end

    def isolated_env
      { "HOME" => @home, "RUBYOPT" => "", "BRAIN_URL" => nil, "BRAIN_TOKEN" => nil, "BRAIN_DATA_DIR" => nil,
        "BRAIN_APP_DIR" => nil, "XDG_CONFIG_HOME" => nil, "XDG_DATA_HOME" => nil }
    end

    def save_config(url:, token:, mode: 0o600)
      path = File.join(@home, ".config/brain/cli.json")
      FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
      File.write(path, JSON.generate({ "url" => url, "token" => token }))
      File.chmod(mode, path)
    end

    def assert_refusal(code, exit_code, (status, out, err))
      assert_equal exit_code, status.exitstatus, "#{out}#{err}"
      assert_equal [ false, code ], JSON.parse(out).values_at("ok").push(JSON.parse(out).dig("error", "code")), out
    end

    def requests
      [].tap { |list| list << @requests.pop until @requests.empty? }
    end

    # A server that answers anything with a page echoing the request's headers, as a development debug page does.
    def with_echoing_server(status)
      server = TCPServer.new("127.0.0.1", 0)
      thread = Thread.new do
        loop do
          client = server.accept
          headers = []
          while (line = client.gets) && line != "\r\n"
            headers << line
          end
          body = "<html><pre>HTTP_AUTHORIZATION #{headers.join}</pre></html>"
          client.write "HTTP/1.1 #{status} X\r\nContent-Type: text/html\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
          client.close
        end
      rescue IOError
      end
      yield "http://127.0.0.1:#{server.addr[1]}"
    ensure
      server&.close
      thread&.join(1)
    end

    def with_server(host: "127.0.0.1")
      app = Rails.application
      recorder = ->(env) { @requests << "#{env["REQUEST_METHOD"]} #{env["PATH_INFO"]}"; app.call(env) }
      server = Puma::Server.new(recorder)
      server.add_tcp_listener(host, 0)
      server.run
      yield "http://#{host.include?(":") ? "[#{host}]" : host}:#{server.connected_ports.first}"
    ensure
      server&.stop(true)
    end

    def ipv6_loopback?
      TCPServer.open("::1", 0) { true }
    rescue SystemCallError, SocketError
      false
    end
end

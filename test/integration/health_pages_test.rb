require "test_helper"
require_relative "../support/login_service"
require_relative "../support/fake_docker"

# Saúde (the owner's pick D of `cfg-saude`, B-07, spec/08 §6), its JSON face for `brain health --json` and
# `brain_health`, its fixes, the support bundle and Desinstalar's gate on Instância (spec/08 §9).
class HealthPagesTest < ActionDispatch::IntegrationTest
  include MachineZone
  include ConnectedAgent

  READ_TOKEN = "saude-read-token"
  WRITE_TOKEN = "saude-write-token"

  setup { travel_to Time.utc(2026, 12, 14, 15) }

  test "shows what asks for a fix in cards with their buttons, and the rest folded in one line" do
    connect_agent
    @health_machine.mode = 0o755
    @health_machine.free_bytes = 300.megabytes
    sign_in_as_owner

    get settings_health_path

    assert_select "h1", text: "Saúde"
    assert_select "header p", text: "2 checagens precisam de você. Cada uma tem o botão que conserta."
    assert_select "[data-health-problems] article", count: 2
    assert_select "[data-health-problems] article:first-child[data-check=disk] h2", text: "Disco"
    assert_select "article[data-check=disk] .badge", text: "erro"
    assert_select "article[data-check=instance] [data-checked-at]", text: "checado agora"
    assert_select "article[data-check=instance] button[data-command=health-fix][data-safe=true]", text: "Reparar"
    assert_select "[data-health-in-order]:not([open]) summary", text: /13 checagens em ordem/
    assert_select "button[data-command=health-fix-safe][aria-keyshortcuts=f]", text: "Corrigir tudo o que é seguro"
    assert_select "button[data-command=health-recheck][aria-keyshortcuts=r]", text: "Checar de novo"
    assert_select "form[data-turbo=false] button[data-command=support-bundle][aria-keyshortcuts=s]", text: "Pacote de suporte"
    assert_no_broken_text
  end

  # Issue #112: how many records the search misses, and the fix that puts them in it, one of the safe ones.
  test "says how many saved records the search does not find, and puts them in it" do
    connect_agent
    Search.repair
    Search.index.remove(tasks(:forno))
    @health_machine.search_standing = Search::Standing.new
    sign_in_as_owner

    get settings_health_path
    assert_select "article[data-check=search] h2", text: "Busca"
    assert_select "article[data-check=search] p", text: /\A1 registro está salvo, mas a busca não o encontra/
    assert_select "article[data-check=search] button[data-command=health-fix][data-safe=true]", text: "Refazer a busca"

    post settings_health_finding_fix_path("search")
    assert_equal 1, Event.find_by!(action: "health_search_repaired").particulars["written"]
    assert_includes Search::Query.new("forno").records, tasks(:forno)
  end

  # P5-01: what Brain's watch found about the memory runtime, with the Reparar that starts its repair's live job.
  test "shows the memory runtime's problem in a card whose Reparar is never one of the safe fixes" do
    extensions(:hindsight).update!(enabled: true)
    Memory::Runtime::State.new(@health_machine.data_dir).update(watch: { "problem" => "server_stopped", "repair" => "start_server" })
    sign_in_as_owner

    get settings_health_path

    assert_select "[data-health-problems] article[data-check=memory] h2", text: "Servidor de memória"
    assert_select "article[data-check=memory] p", text: /O servidor de memória está parado\./
    assert_select "article[data-check=memory] button[data-command=health-fix][data-safe=false]", text: "Reparar"
  end

  test "opens the line of checks in order when nothing asks for a fix, and sends a check without a fix to its screen" do
    connect_agent
    sign_in_as_owner
    get settings_health_path

    assert_select "[data-health-none]", text: "✓ Nenhuma checagem pede conserto."
    assert_select "[data-health-in-order][open]"
    assert_select "header p", text: "Tudo em ordem. Uma linha por checagem, com o botão que conserta."

    Extension.create!(name: "jira", version: "1.0.0", enabled: true)
    Source.create!(kind: "jira", key: "FORNO", window: "7d", consecutive_failures: 4)
    post settings_health_check_path
    follow_redirect!
    assert_select "article[data-check=sources] a[href='/configuracoes/fontes']", text: "Abrir Fontes"
    assert_select "article[data-check=sources] button", count: 0
  end

  # P4-08d: the daily drift check's card, in plain words, with Agentes one click away and no fix of its own.
  test "shows an agent that drifted in a card that sends the owner to Agentes" do
    connect_agent "claude-code"
    connect_agent "codex"
    File.chmod(0o644, File.join(@harness_machine.root, ".config/brain/agents/codex.token"))
    sign_in_as_owner

    get settings_health_path

    within_card = "[data-health-problems] article[data-check=agents]"
    assert_select "#{within_card} h2", text: "Agentes"
    assert_select "#{within_card} p", text: /\ACodex: outras contas deste computador podem ler o arquivo do token\. Na tela Agentes/
    assert_select "#{within_card} a[href='/configuracoes/agentes']", text: "Abrir Agentes"
    assert_select "#{within_card} button", count: 0
    assert_no_match @harness_machine.root, response.body
    assert_no_broken_text
  end

  # P4-11b: the round that read nothing, in plain words, with Sincronizar agora on the card — never an agent probe —
  # and Rotina one click away.
  test "shows the round that read nothing in a card whose button is Sincronizar agora, and sends the owner to Rotina" do
    round = acting_as(:owner) { AutoSync.start_now }
    round.steps.find { it.key == "agent" }.fail_with("A rotina rodou e não trouxe nada das fontes: slack-padaria.")
    round.record_reading(pulled: [], missed: [ "slack-padaria" ])
    round.update!(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    sign_in_as_owner

    get settings_health_path

    within_card = "[data-health-problems] article[data-check=auto_sync]"
    assert_select "#{within_card} h2", text: "Auto-sync"
    assert_select "#{within_card} p",
      text: /\AA última rodada do Auto-sync rodou e não trouxe nada das fontes: slack-padaria\. Sincronizar agora roda de novo, com ou sem agente\.\z/
    assert_select "form[action=?] button[data-command=auto-sync-run][aria-keyshortcuts=a]", settings_routine_auto_sync_round_path,
      text: "Sincronizar agora"
    assert_select "#{within_card} a[href='/configuracoes/rotina']", text: "Abrir Rotina"
    assert_no_broken_text
  end

  test "fixes one check from its card, and the safe ones all at once, never one that is not safe" do
    @health_machine.mode = 0o755
    sign_in_as_owner

    post settings_health_finding_fix_path("instance")
    assert_redirected_to settings_health_path
    assert_equal "Instância e pasta de dados: consertado.", flash[:notice]
    assert_equal "owner", Event.find_by!(action: "health_instance_repaired").presence

    @health_machine.mode = 0o755
    @health_machine.data_dir.join("storage").mkpath
    @health_machine.data_dir.join("production.sqlite3").write("antigo")
    @health_machine.data_dir.join("storage/production.sqlite3").write("novo")

    post settings_health_safe_fixes_path
    assert_equal "Corrigido 1 item seguro: Instância e pasta de dados.", flash[:notice]
    assert @health_machine.data_dir.join("production.sqlite3").exist?

    post settings_health_safe_fixes_path
    assert_equal "Nada seguro para corrigir agora: o que sobrou pede uma decisão sua.", flash[:notice]
  end

  test "says so when a fix is asked of a check in order" do
    sign_in_as_owner

    post settings_health_finding_fix_path("instance")

    assert_equal "Instância e pasta de dados: não há o que consertar agora.", flash[:alert]
  end

  test "answers the checks as JSON to the owner and to an agent's read token, never to a request without one" do
    with_tokens do
      get settings_health_path(format: :json)
      assert_response :unauthorized

      get settings_health_path(format: :json), headers: bearer("um-token-que-nao-existe")
      assert_response :unauthorized

      get settings_health_path(format: :json), headers: bearer(READ_TOKEN)
      assert_response :success
      body = response.parsed_body
      assert body["ok"]
      checks = body.dig("data", "checks")
      assert_equal Health::Checks.all.map(&:check), checks.map { it["check"] }
      assert_equal({ "check" => "instance", "title" => "Instância e pasta de dados", "level" => "ok", "reason" => "ok", "fix" => nil, "screen" => nil },
        checks.first.except("cause", "checked_at"))
      assert_equal "2026-12-14T15:00:00Z", checks.first["checked_at"]
    end
  end

  test "names the fix and whether it is safe in the JSON, and the screen of a check without one" do
    @health_machine.mode = 0o755
    Harness.delete_all
    sign_in_as_owner

    get settings_health_path(format: :json)

    checks = response.parsed_body.dig("data", "checks").index_by { it["check"] }
    assert_equal({ "label" => "Reparar", "safe" => true }, checks["instance"]["fix"])
    assert_equal "/configuracoes/agentes", checks["agents"]["screen"]
    assert_equal "2 checagens precisam de você. Cada uma tem o botão que conserta.", response.parsed_body["summary"]
  end

  test "keeps every fix of Saúde, and its bundle, from an agent alone" do
    @health_machine.mode = 0o755

    with_tokens do
      [ settings_health_finding_fix_path("instance", format: :json), settings_health_safe_fixes_path(format: :json),
        settings_health_support_bundle_path(format: :json) ].each do |path|
        post path, headers: bearer(WRITE_TOKEN)
        assert_response :forbidden, path
      end
    end
    assert_equal 0o755, @health_machine.mode
    assert_empty Event.where("action LIKE 'health_%'")
  end

  test "downloads the support bundle as a zip with no data" do
    sign_in_as_owner

    post settings_health_support_bundle_path

    assert_response :success
    assert_equal "application/zip", response.media_type
    assert_match(/attachment; filename="brain-suporte-20261214-150000.zip"/, response.headers["Content-Disposition"])
    assert response.body.start_with?("PK\x03\x04".b)
    assert_not_includes response.body.b, tasks(:forno).title.b
  end

  test "offers the support bundle and Desinstalar on Instância, and opens the gate with every item ticked" do
    sign_in_as_owner

    get settings_instance_path
    assert_select "[data-support-bundle] button[data-command=support-bundle]", text: "Pacote de suporte"
    assert_select "[data-danger-zone] a[href='/configuracoes/instancia/desinstalar'][aria-keyshortcuts=u]", text: "Desinstalar…"
    assert_select "[data-uninstall-gate]", count: 0

    get settings_instance_uninstall_path
    assert_select "[data-uninstall-gate] h2", text: "Desinstalar o Brain"
    assert_select "[data-uninstall-gate] input[type=checkbox][name='uninstall[items][]'][checked]", count: 5
    assert_select "[data-uninstall-gate] input[name='uninstall[delete_data]'][type=checkbox]:not([checked])"
    assert_select "[data-uninstall-gate] span", text: /digite o nome da pasta de dados: \S+/
    assert_select "nav[aria-label='Seções de Configurações'] a.menu-active", text: "Instância"
    assert_no_broken_text
  end

  test "says before the press what goes and what stays, and why, when another data folder's Brain is here, and again after it" do
    defaults = [ Uninstall.spawner, Uninstall.availability, Uninstall.systemd ]
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = ->(*, **) { }, -> { true }, -> { false }
    sign_in_as_owner
    instance = Uninstall.launcher.call
    assert_not_equal Dir.home, instance.home.to_s, "this test writes a service file: never in the real home"
    service = (instance.macos? ? instance.launchd_plist : instance.systemd_unit).tap { it.dirname.mkpath }
    service.write(LoginService.file("/outra", macos: instance.macos?))

    get settings_instance_uninstall_path
    assert_equal %w[ service icon command agents ], css_select("[data-uninstall-gate] input[name='uninstall[items][]'][type=checkbox]").map { it["value"] }
    assert_select "[data-uninstall-gate] label", text: "Desligar este Brain (o serviço de login fica)"
    assert_select "[data-uninstall-gate] [data-staying=service]", text: /é do Brain de outra pasta de dados/
    kept = "As versões do Brain guardadas nesta máquina: ficam, porque o Brain não tem certeza de que nenhum outro Brain deste computador usa estas. " \
      "Estão em #{instance.app_dir}. Se não houver outro, você pode apagar essa pasta à mão."
    assert_select "[data-uninstall-gate] [data-staying=versions]", text: kept

    post settings_instance_uninstall_path, params: { uninstall: { items: Uninstall::DETACHED } }
    assert_select "[data-uninstall-started]", text: /Saem: O ícone do app e O comando do Brain no terminal\./
    assert_select "[data-uninstall-started] [data-staying]", count: 2
    assert_select "[data-uninstall-started] [data-staying=versions]", text: kept

    Uninstall.started = nil
    service.write("cortado")
    get settings_instance_uninstall_path
    assert_select "[data-uninstall-gate] form", count: 0
    assert_select "[data-uninstall-blocked]", text: /não consegue ler o arquivo do serviço de login.*reinstalar o Brain/
    post settings_instance_uninstall_path, params: { uninstall: { items: Uninstall::ITEMS, delete_data: "1", confirmation: instance.data_dir.basename.to_s } }
    assert_response :unprocessable_entity
    assert_select "[data-uninstall-blocked]", count: 1
    assert_select "[data-uninstall-started]", count: 0
  ensure
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = defaults
  end

  test "says of the memory server and the agents what goes, what stays and where, before the press and after it" do
    defaults = [ Uninstall.spawner, Uninstall.availability, Uninstall.systemd ]
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = ->(*, **) { }, -> { true }, -> { false }
    Memory::Runtime.machine = machine = FakeRuntimeMachine.new(data_dir: @health_machine.data_dir)
    docker = FakeDocker.new(machine)
    Memory::Runtime::State.new(machine.data_dir).update(image: Memory::Runtime::Compose::PINNED_IMAGE)
    docker.serve(machine.data_dir)
    sign_in_as_owner

    get settings_instance_uninstall_path
    assert_select "[data-uninstall-gate] input[name='uninstall[items][]'][type=checkbox][checked]", count: 6
    assert_select "[data-uninstall-about=memory]", text: /ficam no Docker, em brain3-memory_brain3-hindsight-data e brain3-memory_brain3-hindsight-auth.*Se você desmarcar, ele continua ligado/m
    assert_select "[data-uninstall-about=agents]", text: /Claude Code: sai tudo o que o Brain pôs, mesmo o que você mudou ali.*Se você desmarcar/m
    assert_select "[data-uninstall-silent]", 0
    assert_equal %w[ tools memory_tools window ], css_select("[data-uninstall-gate] [data-always]").map { it["data-always"] }
    assert_no_broken_text

    docker.off = true
    get settings_instance_uninstall_path
    assert_select "[data-uninstall-silent]", text: /O Docker não respondeu agora/
    post settings_instance_uninstall_path, params: { uninstall: { items: Uninstall::ITEMS } }
    assert_select "[data-uninstall-left] li", text: /O servidor de memória \(o contêiner brain3-hindsight, no Docker\) pode continuar ligado/
    assert_select "[data-uninstall-note]", text: /o-que-ficou\.txt/
    assert_select "[data-uninstall-memory-kept]", 0
    assert_select "[data-uninstall-started] p", { text: /Saem:.*Hindsight/, count: 0 }, "what stayed is not said to leave"

    docker.off = false
    again = -> { Uninstall.started = nil }
    again.call
    post settings_instance_uninstall_path, params: { uninstall: { items: Uninstall::ITEMS } }
    assert_select "[data-uninstall-left]", 0
    assert_select "[data-uninstall-memory-kept]", text: /ficam no Docker, em brain3-memory/
    assert_no_broken_text

    again.call
    get settings_instance_uninstall_path
    assert_select "[data-uninstall-about=memory]", text: /já não está no Docker: só ficaram os textos/
    assert_select "[data-uninstall-about=memory]", { text: /Se você desmarcar, ele continua/, count: 0 }, "nothing is on"

    docker.serve("/outra")
    get settings_instance_uninstall_path
    assert_select "[data-staying=memory]", text: %r{contêiner brain3-hindsight, da pasta /outra, que outra pasta de dados criou.*brain3-memory}
    docker.containers.clear
    Memory::Runtime::State.new(machine.data_dir).update(image: nil)
    get settings_instance_uninstall_path
    assert_select "[data-staying=memory]", text: /não consegue saber de quem são/
  ensure
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = defaults
  end

  test "the last page says what he left unticked, and whether Brain stops, and stays on a reload, a second press and a live update" do
    defaults = [ Uninstall.spawner, Uninstall.availability, Uninstall.systemd ]
    started = []
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = ->(*, **) { started << true }, -> { true }, -> { false }
    Memory::Runtime.machine = machine = FakeRuntimeMachine.new(data_dir: @health_machine.data_dir)
    docker = FakeDocker.new(machine)
    Memory::Runtime::State.new(machine.data_dir).update(image: Memory::Runtime::Compose::PINNED_IMAGE)
    docker.serve(machine.data_dir)
    sign_in_as_owner

    get settings_instance_uninstall_path
    assert_select "#owner_pages", 1
    assert_select "[data-uninstall-gate] form > p", text: "Marque o que sai. Seus dados só saem se você marcar “Apagar também meus dados”."

    post settings_instance_uninstall_path, params: { uninstall: { items: %w[ service icon ] } }
    assert_response :created
    assert_select "header p", text: /O Brain para em instantes/
    assert_select "[data-uninstall-unticked]", text: /Ficam, porque você não marcou: O comando.*servidor de memória/m
    assert_select "[data-unticked=memory]", text: /continua no Docker, que o liga sozinho, com os textos que ele leu, em brain3-memory/
    assert_select "[data-unticked=agents]", text: /Claude Code: cada agente continua chamando o Brain/
    assert_select "#owner_pages", 0

    [ -> { get settings_instance_uninstall_path }, -> { post settings_instance_uninstall_path, params: { uninstall: { items: Uninstall::ITEMS } } } ].each do |press|
      press.call
      assert_select "[data-uninstall-started] p", text: /Saem: O serviço que mantém o Brain no ar e O ícone do app/
      assert_select "[data-uninstall-gate]", 0
    end
    assert_equal [ 1, 1 ], [ started.size, docker.containers.size ]

    travel 3.minutes
    get settings_instance_uninstall_path
    assert_select "[data-uninstall-gate]", 1, "a Brain still here after its uninstaller's time may be asked again"

    docker.off = true
    post settings_instance_uninstall_path, params: { uninstall: { items: %w[ icon ] } }
    assert_select "h1", text: "Tirando o que você marcou"
    assert_select "[data-unticked=memory]", text: /O Docker não respondeu: o contêiner do servidor de memória pode continuar lá/
    assert_select "header p", text: /O Brain continua no ar/
    assert_select "[data-unticked=agents]", 0
  ensure
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = defaults
  end

  test "says under the box what goes with the data, and on the last page too" do
    defaults = [ Uninstall.spawner, Uninstall.availability, Uninstall.systemd ]
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = ->(*, **) { }, -> { true }, -> { false }
    data = @health_machine.data_dir
    home = Pathname(Dir.mktmpdir("casa-da-padaria-"))
    Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data.to_s }, home:) }
    %w[ master.key credentials.yml.enc ].each { data.join(it).write("da padaria demo") }
    sign_in_as_owner
    get settings_instance_uninstall_path
    assert_select "[data-uninstall-backups]", 0
    assert_select "[data-always=backups], [data-always=backups_unread], [data-always=logs], [data-uninstall-about=command]", 0

    Backup::Folder.default.path.join("brain-backup-2026-12-13-030000").mkpath
    token = acting_as(:owner) { AccessToken.issue(scopes: %w[ read ], name: "Terminal da padaria") }.token
    Pathname(@harness_machine.root).join(".config/brain/cli.json").tap { it.dirname.mkpath && it.write({ token: }.to_json) }
    Uninstall.launcher.call.logs_dir.mkpath
    get settings_instance_uninstall_path
    assert_select "[data-uninstall-backups]", text: "As cópias de backup que estão dentro da pasta de dados são apagadas junto."
    assert_select "[data-uninstall-about=command]", text: %r{autorização do terminal, em ~/\.config/brain/cli\.json}
    assert_select "[data-always=logs]", 1

    post settings_instance_uninstall_path, params: { uninstall: { items: %w[ service ], delete_data: "1", confirmation: data.basename.to_s } }
    assert_select "[data-uninstall-data]", text: /também é apagada, como você pediu\. As cópias de backup que estavam dentro dela são apagadas junto/
    assert_select "[data-uninstall-terminal]", text: %r{em ~/\.config/brain/cli\.json, fica com o comando}
  ensure
    FileUtils.rm_rf(home) if home
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = defaults
  end

  test "says there is nothing to uninstall in a checkout, and starts nothing" do
    sign_in_as_owner

    post settings_instance_uninstall_path, params: { uninstall: { items: %w[ icon ] } }

    assert_response :unprocessable_entity
    assert_select "#toasts .alert-error", text: /não foi instalado nesta máquina/
    assert_empty Event.where(action: "uninstall_started")
  end

  test "shows the gate's errors and keeps the data folder when its name is not typed" do
    sign_in_as_owner

    post settings_instance_uninstall_path, params: { uninstall: { items: %w[ service ], delete_data: "1", confirmation: "outra" } }

    assert_response :unprocessable_entity
    assert_select "[data-uninstall-errors]", text: /digite o nome da pasta de dados/
    assert_empty Event.where(action: "uninstall_started")
  end

  test "starts the uninstall for the owner and answers its last page" do
    spawned, defaults = [], [ Uninstall.spawner, Uninstall.availability, Uninstall.systemd ]
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = ->(argv, env:) { spawned << argv }, -> { true }, -> { false }
    sign_in_as_owner

    post settings_instance_uninstall_path, params: { uninstall: { items: %w[ service icon ] } }

    assert_response :success
    assert_select "h1", text: "Desinstalando o Brain"
    assert_select "[data-uninstall-started]", text: /Saem: O serviço que mantém o Brain no ar e O ícone do app\./
    assert_select "[data-uninstall-started]", text: /Seus dados ficam na pasta de dados/
    assert_equal 1, spawned.size
  ensure
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = defaults
  end

  test "keeps Desinstalar from an agent's token" do
    with_tokens do
      post settings_instance_uninstall_path(format: :json), params: { uninstall: { items: %w[ icon ] } }, headers: bearer(WRITE_TOKEN)
    end

    assert_response :forbidden
    assert_empty Event.where(action: "uninstall_started")
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def with_tokens(&)
      Brain::BearerAuth.with_tokens(READ_TOKEN => { client_id: "agente-leitura", scopes: %w[ read ] },
        WRITE_TOKEN => { client_id: "agente-escrita", scopes: %w[ read write ] }, &)
    end

    def bearer(token) = { "Authorization" => "Bearer #{token}" }
end

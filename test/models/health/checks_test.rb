require "test_helper"
require "support/package_fixtures"

# Saúde's checks (B-07, spec/08 §6), the port of Brain 2's `doctor`: one finding per check, with its level, its cause in
# plain words, never a path or a command (L-07), when it ran and what fixes it. P8-07's "done when": a failing state
# per check, each read from the fake machine (FakeHealthMachine) or the fixtures.
class Health::ChecksTest < ActiveSupport::TestCase
  include TaskTestHelper
  include ConnectedAgent, PackageFixtures

  test "lists the Core's checks in the spec's order, in order on a healthy machine, with when they ran" do
    connect_agent "claude-code"
    findings = Health::Checks.all

    assert_equal %w[ instance database search storage disk originals moves agents sources auto_sync clock service ], findings.first(12).map(&:check)
    assert_equal Time.current, findings.first.checked_at
    findings.first(12).each { assert_equal "ok", it.level, "#{it.check}: #{it.cause}" }
    findings.each { assert_no_match %r{/Users|/home|\bbin/}, it.cause, it.check }
  end

  # --- instance -----------------------------------------------------------------------------------------------------

  test "says what is wrong with the search: records out of it, entries of none, or a table that does not hold together" do
    standing = FakeHealthMachine::SearchInOrder
    {
      { search_standing: standing.new(out: 3, leftovers: 2) } => [ "aviso", /\A3 registros estão salvos, mas a busca não os encontra.*: TASK-0001, TASK-0002 e TASK-0003\./ ],
      { search_standing: standing.new(out: 0, leftovers: 2) } => [ "aviso", /\AA busca ainda guarda 2 registros que já não existem/ ],
      { search_damaged: true } => [ "erro", /só um backup resolve, e o conserto avisa/ ]
    }.each do |wrong, (level, cause)|
      wrong.each { |name, value| @health_machine.public_send("#{name}=", value) }

      finding = Health::Checks.search
      assert_equal [ level, "search" ], [ finding.level, finding.fix ]
      assert_match cause, finding.cause
    end
  end

  test "says when no port was free for the phone, and nothing at all where Brain wants none" do
    assert_not_includes Health::Checks.all.map(&:check), "phone"

    ENV["BRAIN_PHONE_PORT"] = "8840"
    assert_finding Health::Checks.phone, "aviso", I18n.t("health.checks.phone.none")
    ENV["BRAIN_PHONE_PORT"] = "oitenta"
    assert_finding Health::Checks.phone, "aviso", I18n.t("health.checks.phone.no_number")
    Brain::PhonePort.number = 8841
    assert_finding Health::Checks.phone, "ok", I18n.t("health.checks.phone.ok")
  ensure
    ENV.delete("BRAIN_PHONE_PORT")
    Brain::PhonePort.number = nil
  end

  test "finds the data folder the owner's alone" do
    assert_finding Health::Checks.instance, "ok", "Brain #{Brain::Constants::VERSION} · a pasta de dados é só sua."
  end

  test "warns when other accounts can read the data folder, with the fix" do
    @health_machine.mode = 0o755

    finding = assert_finding(Health::Checks.instance, "aviso", /Outras contas deste computador podem ler a pasta de dados/)
    assert_equal "instance", finding.repair.check
  end

  test "is an error when Brain cannot write to the data folder" do
    @health_machine.writable = false

    assert_finding Health::Checks.instance, "erro", /O Brain não consegue gravar na pasta de dados/
  end

  test "says a checkout has no data folder of its own" do
    @health_machine.data_folder = false
    @health_machine.mode = 0o755

    assert_finding Health::Checks.instance, "ok", /roda de uma cópia de desenvolvimento/
  end

  # --- database -----------------------------------------------------------------------------------------------------

  test "is an error when a database fails SQLite's quick check, naming it in the owner's words" do
    @health_machine.quick_checks["queue"] = "*** in database main *** Page 7: btreeInitPage() returns error code 11"

    finding = assert_finding(Health::Checks.database, "erro",
      "O banco fila de trabalhos falhou na checagem rápida. O conserto guarda antes uma cópia dele como está, com a falha, na pasta storage-set-aside, ao lado da pasta storage (uma subpasta com a data e a hora), e então refaz os índices. Ele não entra no “Corrigir tudo o que é seguro”. Se não bastar, feche o Brain e restaure a cópia ou um backup.")
    assert_equal [ "database", "broken" ], [ finding.repair.check, finding.reason ]
  end

  test "counts the databases that passed" do
    assert_finding Health::Checks.database, "ok", "Os 2 bancos de dados passaram na checagem rápida."
  end

  # --- storage (issue #218) -----------------------------------------------------------------------------------------

  test "warns when a database is both at the data folder's root and in storage, with a fix that is not safe" do
    root_and_storage("production_queue")

    finding = assert_finding(Health::Checks.storage, "aviso", /\AO banco fila de trabalhos está em dois lugares/)
    assert_not finding.repair.safe?
  end

  test "has nothing to say about storage for a checkout" do
    root_and_storage("production")
    @health_machine.data_folder = false

    assert_finding Health::Checks.storage, "ok", "Os bancos de dados estão no lugar deles, a pasta storage."
  end

  # --- disk ---------------------------------------------------------------------------------------------------------

  test "warns when the disk runs low and is an error when it is almost full" do
    @health_machine.free_bytes = 1_600.megabytes
    finding = assert_finding(Health::Checks.disk, "aviso", "Só 1,6 GB livres no disco da pasta de dados. Libere espaço no computador: " \
      "apague ou mova arquivos grandes que não são do Brain.")
    assert_nil finding.repair, "a cache Brain cleared would free no disk"

    @health_machine.free_bytes = 120.megabytes
    assert_finding Health::Checks.disk, "erro", /quase cheio \(120 MB livres\)/
  end

  test "warns when the system does not say how much space is free" do
    @health_machine.free_bytes = nil

    assert_nil assert_finding(Health::Checks.disk, "aviso", /O sistema não disse/).repair
  end

  # --- originals ------------------------------------------------------------------------------------------------------

  test "finds every original's file in its folder" do
    assert_finding Health::Checks.originals, "ok", "Todos os originais estão na pasta."
  end

  # P-05: the folder is for looking, not for editing, so a file renamed or moved there by hand is a broken original.
  test "reports an original whose file is missing, with the fix that looks for it" do
    File.delete(ActiveStorage::Blob.service.path_for(originals(:manual_forno).file.key))

    finding = assert_finding(Health::Checks.originals, "erro", "O arquivo de 1 original sumiu da pasta (renomeado ou movido à mão): " \
      "SRC-0905 (manual-do-forno.md). O conserto procura o arquivo na pasta e o devolve ao lugar.")
    assert_equal "originals", finding.repair.check
  end

  test "reports every original whose file is missing, in code order" do
    [ :slack_forno, :planta_reforma ].each { File.delete(ActiveStorage::Blob.service.path_for(originals(it).file.key)) }

    finding = Health::Checks.originals

    assert_match(/SRC-0902 \(planta-da-reforma\.md\) e SRC-0904 \(slack-forno-e-farinha\.md\)\. O conserto procura os arquivos/, finding.cause)
    assert_no_match %r{/}, finding.cause
  end

  # A save that a kill cut leaves one (apps/brain #109), and so may the owner. Brain only names it.
  test "names the files in the originals' folder that no original has, once no save can be under way" do
    folder = Pathname(ActiveStorage::Blob.service.root).join("2026/12/documents").tap(&:mkpath)
    strays = Array.new(7) { folder.join("cortado-#{it}.md").tap { |file| file.write("x") } }
    folder.join(".DS_Store").write("x")
    assert_finding Health::Checks.originals, "ok", "Todos os originais estão na pasta."

    # The system dates a file by the real clock.
    travel_to Time.at(Process.clock_gettime(Process::CLOCK_REALTIME)) + 2.hours
    finding = assert_finding(Health::Checks.originals, "aviso", /\A7 arquivos na pasta dos originais não são de nenhum original: 2026\/12\/documents\/cortado-0\.md, .*cortado-4\.md e mais 2\. /)
    assert_nil finding.repair
    assert_no_match(/DS_Store/, finding.cause)

    strays.drop(1).each(&:delete)
    assert_finding Health::Checks.originals, "aviso", /\A1 arquivo na pasta dos originais não é de nenhum original: .*cortado-0\.md\. /
  ensure
    [ *strays, folder.join(".DS_Store") ].each { it.delete if it.exist? }
  end

  # --- agents, sources ----------------------------------------------------------------------------------------------

  test "warns when no agent is connected, and sends the owner to Agentes" do
    AccessToken.delete_all
    Harness.delete_all

    finding = assert_finding(Health::Checks.agents, "aviso", "Nenhum agente conectado: o Brain ainda não lê nada.")
    assert_equal [ nil, "agents" ], [ finding.repair, finding.link ]
  end

  test "names the agents connected, each read back from its home as Conectar left it" do
    connect_agent "claude-code"
    connect_agent "codex"

    finding = assert_finding(Health::Checks.agents, "ok", "2 agentes conectados: Claude Code e Codex.")
    assert_nil finding.link
  end

  # P4-08d: the daily drift check, in plain words, never a path (L-07).
  test "words what drifted in each agent, sends the owner to Agentes, and keeps the reason a key" do
    connect_agent "claude-code"
    connect_agent "codex"
    FileUtils.rm_rf(File.join(@harness_machine.root, ".claude/skills/brain3"))
    File.chmod(0o644, File.join(@harness_machine.root, ".config/brain/agents/codex.token"))

    finding = assert_finding(Health::Checks.agents, "aviso", "2 agentes mudaram desde que foram conectados. Claude Code: a skill do Brain sumiu; " \
      "Codex: outras contas deste computador podem ler o arquivo do token. Na tela Agentes, Desconectar e depois Conectar refazem o que é do Brain, ou dizem o que precisa de você.")
    assert_equal [ "drift", "agents", nil ], [ finding.reason, finding.link, finding.repair ]
    assert_not_includes finding.cause, @harness_machine.root
  end

  # A Claude Code connected before Conectar installed hooks (P5-06) has everything else in place: the hook alone is
  # drift, and the words point the owner to Agentes as every drift's do.
  test "words an agent connected before the recall hook as missing it, and sends the owner to Agentes" do
    harness = connect_agent "claude-code"
    acting_as(:owner) { harness.update!(hook_installed: false) }

    finding = assert_finding(Health::Checks.agents, "aviso", "Claude Code: o lembrete automático não está na configuração do agente. " \
      "Na tela Agentes, Desconectar e depois Conectar refazem o que é do Brain, ou dizem o que precisa de você.")
    assert_equal [ "drift", "agents" ], [ finding.reason, finding.link ]
  end

  test "words every part of one agent that drifted, and an agent whose config does not read beside one that is fine" do
    assert_finding Health::Checks.agents, "aviso", "Claude Code: o token dele foi revogado, o registro do Brain sumiu da configuração do agente, " \
      "a CLI do Brain, que o registro chama, sumiu desta máquina e o lembrete automático não está na configuração do agente. " \
      "Na tela Agentes, Desconectar e depois Conectar refazem o que é do Brain, ou dizem o que precisa de você."

    connect_agent "claude-code"
    connect_agent "hermes"
    File.write(File.join(@harness_machine.root, ".hermes/config.yaml"), "mcp_servers: [\n")

    finding = assert_finding(Health::Checks.agents, "aviso", /\AHermes: a configuração do agente não se lê\. Na tela Agentes/)
    assert_no_match %r{/}, finding.cause
  end

  test "words every reason a drift can give, in pt-BR, with no path in it" do
    reasons = [ *Harness::Drifting::SERVER.values, *Harness::Drifting::TOKEN_FILE.values, *Harness::Drifting::SKILL.values ]
    reasons += File.read(Rails.root.join("app/models/harness/drifting.rb")).scan(/(?<![\w:]):(\w+_\w+|leftover)\b/).flatten
    reasons << :unreadable

    assert_operator reasons.uniq.size, :>=, 15
    reasons.uniq.each do |reason|
      assert I18n.exists?("health.checks.agents.parts.#{reason}", :"pt-BR"), reason
      assert_no_match %r{/}, I18n.t("health.checks.agents.parts.#{reason}"), reason
    end
  end

  test "words an error the drift check did not foresee as that agent's, reported, never a broken Saúde" do
    connect_agent "claude-code"
    @harness_machine.define_singleton_method(:executable?) { |_path| raise Errno::EIO }

    reported = []
    subscriber = Object.new.tap { |it| it.define_singleton_method(:report) { |error, **| reported << error } }
    Rails.error.subscribe(subscriber)
    finding = Health::Checks.agents

    assert_equal [ "aviso", "drift" ], [ finding.level, finding.reason ]
    assert_match(/\AClaude Code: o Brain não conseguiu ler os arquivos dele\. /, finding.cause)
    assert_equal [ Errno::EIO ], reported.map(&:class)
  ensure
    Rails.error.unsubscribe(subscriber) if subscriber
  end

  test "reads the agents under a read command's guard, as brain_health does for a token" do
    connect_agent "claude-code"
    File.chmod(0o644, File.join(@harness_machine.root, ".config/brain/agents/claude-code.token"))

    assert_equal "drift", ActiveRecord::Base.while_preventing_writes { Health::Checks.agents.reason }
  end

  test "warns about the sources that failed their last reads, and sends the owner to Fontes" do
    Source.create!(kind: "slack", key: "#forno-demo", window: "7d", consecutive_failures: 1)
    assert_finding Health::Checks.sources, "ok", "1 fonte parada: a extensão que a lê está desligada, ou não está neste Brain."

    Extension.create!(name: "jira", version: "1.0.0", enabled: true)
    Source.create!(kind: "jira", key: "FORNO", window: "7d", consecutive_failures: 3)
    finding = assert_finding(Health::Checks.sources, "aviso", "1 fonte falhou nas últimas leituras seguidas: jira FORNO.")
    assert_equal [ nil, "sources" ], [ finding.repair, finding.link ]
  end

  test "warns, when none fails, about the sources that wait for him to name their read tools, only while they would be read" do
    turn_on "slack", "granola", "google", "git_repos"
    forno = Source.create!(kind: "slack", key: "forno-demo", window: "7d")
    Source.create!(kind: "granola", key: "reunioes-demo", window: "7d", read_tools: [ "ler_reuniao" ])
    Source.create!(kind: "gmail", key: "caixa-demo", window: "7d")
    Source.create!(kind: "github", key: "receitas-demo")
    finding = assert_finding(Health::Checks.sources, "aviso", /\A1 fonte espera as ferramentas de leitura: slack forno-demo\. O agente não a lê/)
    assert_equal [ nil, "sources" ], [ finding.repair, finding.link ]

    turn_off "slack"
    assert_equal "ok", Health::Checks.sources.level, "off, nothing is asked of it"
    turn_on "slack"
    forno.update!(read_tools: [ "ler_canal" ])
    assert_equal "ok", Health::Checks.sources.level
    assert_not Source.new(kind: "slack", enabled: false).toolless?, "nothing is asked of one he switched off"
  end

  test "counts the stopped sources apart from those that are read, with no warning" do
    turn_on "google"
    Source.create!(kind: "gmail", key: "caixa-demo", window: "7d")
    assert_finding Health::Checks.sources, "ok", "1 fonte ligada, sem falhas."

    Source.create!(kind: "jira", key: "reforma-demo", window: "7d")
    Source.new(kind: "balcao", key: "caderno-demo", window: "7d").save!(validate: false)
    Source.create!(kind: "slack", key: "forno-demo", window: "7d", enabled: false)
    assert_finding Health::Checks.sources, "ok", "1 fonte ligada, sem falhas. 2 fontes paradas: a extensão que as lê está desligada, ou não está neste Brain."
  end

  # --- auto_sync (P4-11b) ---------------------------------------------------------------------------------------------

  test "says nothing of the last round while it does not ask for a fix, and with no round at all" do
    assert_finding Health::Checks.auto_sync, "ok", "A última rodada do Auto-sync não pede nada de você."

    acting_as(:owner) { AutoSync.start_now }.tap do |round|
      round.update!(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    end
    assert_finding Health::Checks.auto_sync, "ok", "A última rodada do Auto-sync não pede nada de você."
  end

  test "names the round that read nothing, with the sources it missed, and sends the owner to Rotina" do
    round = acting_as(:owner) { AutoSync.start_now }
    round.steps.find { it.key == "agent" }.fail_with("A rotina rodou e não trouxe nada das fontes: slack-padaria e caixa-da-padaria.")
    round.record_reading(pulled: [], missed: %w[ caixa-da-padaria slack-padaria ])
    round.update!(status: Run::STATUSES[:succeeded], finished_at: Time.current)

    finding = assert_finding(Health::Checks.auto_sync, "aviso",
      "A última rodada do Auto-sync rodou e não trouxe nada das fontes: caixa-da-padaria e slack-padaria. " \
      "Sincronizar agora roda de novo, com ou sem agente.")
    assert_equal [ nil, "routine" ], [ finding.repair, finding.link ]
  end

  test "lets the round that failed for another reason alone, and a later round clear the card" do
    round = acting_as(:owner) { AutoSync.start_now }
    round.steps.find { it.key == "agent" }.fail_with("O agente não respondeu a tempo. O que ele gravou fica; a próxima rodada segue de lá.")
    round.update!(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    # The words are the run's, on Rotina: this check only speaks for the round that read nothing.
    assert_finding Health::Checks.auto_sync, "ok", "A última rodada do Auto-sync não pede nada de você."

    later = acting_as(:owner) { AutoSync.start_now }
    later.steps.find { it.key == "agent" }.fail_with("A rotina rodou e não trouxe nada das fontes: slack-padaria.")
    later.record_reading(pulled: [], missed: [ "slack-padaria" ])
    later.update!(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    assert_finding Health::Checks.auto_sync, "aviso", /não trouxe nada das fontes: slack-padaria/
  end

  # --- clock, service -----------------------------------------------------------------------------------------------

  test "warns when Brain had to fall back on a zone the machine did not give" do
    @health_machine.zone_source, @health_machine.zone_name = :fallback, "UTC"

    finding = assert_finding(Health::Checks.clock, "aviso", /usa UTC: as datas podem cair um dia antes ou depois/)
    assert_nil finding.repair
  end

  test "names the machine's own zone" do
    assert_finding Health::Checks.clock, "ok", "America/Sao_Paulo, o fuso da máquina."
  end

  test "reads each state of the login service, with a fix only for one that something else turned off" do
    { checkout: "ok", running: "ok", off: "ok", still_on: "aviso", not_ours: "aviso", unreadable: "aviso", not_loaded: "aviso", disabled: "aviso", missing: "erro", none: "aviso" }.each do |state, level|
      @health_machine.service = state
      finding = Health::Checks.service

      assert_equal [ level, state.to_s ], [ finding.level, finding.reason ], state
      state == :disabled ? assert_equal("service", finding.repair.check) : assert_nil(finding.repair, state)
    end

    @health_machine.service, @health_machine.system_name = :running, "wsl"
    assert_finding Health::Checks.service, "ok", /quando o WSL2 abre, e não quando você entra no Windows/
  end

  # --- update -------------------------------------------------------------------------------------------------------

  test "says the version is the newest when nothing waits, and warns when a newer one does, with the screen that applies it" do
    assert_finding Health::Checks.update, "ok", "Você está na versão #{Brain::Constants::VERSION}, a mais nova que o Brain conhece."

    Update.state.write("available" => { "version" => "3.99.1" })
    finding = assert_finding(Health::Checks.update, "aviso", /A versão 3.99.1 está disponível \(a instalada é a #{Brain::Constants::VERSION}\)/)
    assert_equal "update", finding.link
    assert_nil finding.repair
  end

  test "warns of an update that was switched back, and is an error when the switch-back itself could not finish" do
    Update.state.write("available" => { "version" => "3.99.1" })
    Update.job.start({ "version" => "3.99.1", "from" => Brain::Constants::VERSION })
    Update.job.finish(:rolled_back, reason: :health)

    assert_finding Health::Checks.update, "aviso", /A versão 3.99.1 falhou e o Brain voltou sozinho para a #{Brain::Constants::VERSION}, com seus dados como estavam/

    Update.job.path.delete
    Update.job.start({ "version" => "3.99.1", "from" => Brain::Constants::VERSION })
    Update.job.finish(:failed, reason: :migration, rollback: "incomplete")
    assert_finding Health::Checks.update, "erro", /não conseguiu voltar sozinha. Seus dados estão guardados nas pastas da atualização/
  end

  test "is an error, in plain words, after an update was cut short and put back at the next start, until the owner has read it" do
    Update.job.start({ "version" => "3.99.1", "from" => Brain::Constants::VERSION })
    Update.job.finish(:rolled_back, reason: :interrupted, rollback: "done", backup: "update-3.0.0-to-3.99.1")

    assert_finding Health::Checks.update, "erro", /foi interrompida no meio.*desfez a troca de pastas e ficou na versão #{Brain::Constants::VERSION}, com os dados de antes/

    Update.job.settle
    assert_not_equal "erro", Health::Checks.update.level
  end

  test "is an error when the old version did not start by itself after the way back, until the owner has read it (#270)" do
    Update.job.start({ "version" => "3.99.1", "from" => Brain::Constants::VERSION })
    Update.job.finish(:rolled_back, reason: :health, rollback: "done")
    Update.job.update { it["start_failed"] = true }

    assert_finding Health::Checks.update, "erro", /não ligou sozinho depois da volta/

    Update.job.settle
    assert_not_equal "erro", Health::Checks.update.level
  end

  test "is an error when a switch is left open with its updater gone, unless this Brain is the new version, sound, and would close it (#270)" do
    Update.job.start({ "version" => "3.99.1", "from" => Brain::Constants::VERSION })
    Update.job.update { it.merge!("updater" => true, "journal" => "started", "failure" => "health") }

    assert_finding Health::Checks.update, "erro", /A atualização para a versão 3.99.1 ficou aberta/

    Update.job.update { it.merge!("plan" => { "version" => Brain::Constants::VERSION, "from" => Brain::Constants::VERSION }) }
    assert_not_equal "erro", Health::Checks.update.level, "this Brain is the new version and sound: the running app closes it"

    Update.job.update { it["journal"] = "rolling_back" }
    assert_finding Health::Checks.update, "erro", /ficou aberta/

    holder = Brain::Updater::Job.new(Update.directory)
    holder.hold!
    assert_not_equal "erro", Health::Checks.update.level, "an updater that lives is not stuck"
  ensure
    holder&.release
  end

  # --- extensions ---------------------------------------------------------------------------------------------------

  test "tells each package left out, and each one that is on with its folder gone, and the support bundle names neither" do
    write_package(files: { "app.js" => "x" })
    write_package("Pão <b>")
    Extension.create!(name: "sumida_demo", kind: "declarative", version: "1.0.0", enabled: true)

    with_packages do
      findings = Health::Checks.packages
      assert_equal [ "Extensão Pão <b>", "Extensão pedidos_demo", "Extensão sumida_demo" ], findings.map(&:title).sort
      assert_equal [ "erro" ], findings.map(&:level).uniq
      assert_equal I18n.t("extensions.errors.package_missing"), findings.find { it.check == "sumida_demo.package" }.cause
      bundle = Health::SupportBundle.new(report: Health::Report.new(findings))
      assert_empty findings.select { bundle.send(:official_check?, it) }
    end
  end

  test "marks an extension's finding so the support bundle never carries its cause" do
    finding = Health::Checks::Finding.new(check: "oven.temperature", level: "aviso", cause: "Forno da marina-demo frio", reason: "extension", label: "Forno")

    assert_equal [ "Forno", "extension" ], [ finding.title, finding.reason ]
    assert_nil finding.repair
  end

  private
    def assert_finding(finding, level, cause)
      assert_equal level, finding.level, finding.cause
      cause.is_a?(Regexp) ? assert_match(cause, finding.cause) : assert_equal(cause, finding.cause)
      finding
    end

    def root_and_storage(name)
      @health_machine.data_dir.join("storage").mkpath
      @health_machine.data_dir.join("#{name}.sqlite3").write("antigo")
      @health_machine.data_dir.join("storage/#{name}.sqlite3").write("novo")
    end
end

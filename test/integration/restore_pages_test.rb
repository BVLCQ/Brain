require "test_helper"
require "support/package_fixtures"

# "Restaurar…" and "Voltar para a anterior" on Configurações › Backup (P6-05c; spec/06 §6; the owner's pick B of `cfg-backup`): the
# gate that says what they do and binds it, who may, the live job through the restart, and how it ended.
class RestorePagesTest < ActionDispatch::IntegrationTest
  include MachineZone, GateLines, Restoring, KeptBrain, PackageFixtures

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/configuracoes/backup" }.freeze

  test "says before he confirms what goes, what stays closed and what follows, then restores, tells it, and goes back" do
    copy = with_a_copy
    in_person do
      [ "Ligar para o moinho", "Pintar o portão" ].each { Task.open(title: it, list: "mine") }
      tasks(:vitrine).edit(title: "Outra vitrine")
      AccessToken.issue(name: "agente-demo", scopes: %w[ read ])
    end

    open_gate copy: copy.name
    assert_includes shown, "A cópia: “#{copy.name}”, de #{at(copy.moment)}."
    assert_includes shown, "O Brain de hoje tem e ele não: 2 tarefas."
    assert_includes shown, "1 registro que mudou depois volta a ser como era."
    assert_includes shown, "O acesso que estes agentes têm hoje não vale nesse Brain, e você os conecta de novo em Agentes: “agente-demo”."
    %w[ keeps restarts keys ].each { assert_includes shown, I18n.t(it, scope: "restores.gate") }
    assert_nil Backup::Restore.job.read, "nothing before his yes"

    confirm copy: copy.name
    assert_redirected_to settings_backup_path
    started = Event.where(action: "restore_started").sole
    assert_equal "backup.restore", Approval.where(approvable: started).sole.command

    get settings_backup_path
    assert_select "[data-restore-job][data-controller=update-job] li[data-step]", 8
    assert_select "[data-command=backup-restore]:not([disabled])", 0
    assert_select "[data-command=backup][disabled]", 1
    assert_select "[data-restore-job]", text: /o que você escrever agora fica só no Brain de hoje/
    signature = polled
    perform_enqueued_jobs
    first_start
    assert_not_equal signature, polled, "so the page that waited draws itself again"

    # It is told some seconds after it ends, packages and all, and his page asks until then.
    Backup::Restore.job.update { it["settled"] = false }
    telling = polled
    get settings_backup_path
    assert_select "[data-restore=done][data-controller=update-job][data-update-job-signature-value='#{telling}']"
    Backup::Restore.job.update { it["settled"] = true }
    assert_not_equal telling, polled

    get settings_backup_path
    assert_select "[data-restore=done][data-controller]", 0
    assert_select "[data-restore=done] [data-restore-outcome]", text: /Este Brain é o de #{at(copy.moment)}.*continua guardado inteiro/m
    kept = Backup::Restore.kept.sole
    assert_select "[data-restore-kept='#{kept.name}']", text: /até #{at(kept.moment)}. Ocupa \d/ do
      assert_select "button[data-command=restore-back][data-row-key=v]", text: "Voltar para a anterior"
    end
    assert_no_broken_text

    open_gate kept: kept.name
    assert_includes shown, "O Brain anterior, como estava em #{at(kept.moment)}."
    assert_not_includes shown, I18n.t("restores.gate.keys")
    confirm kept: kept.name
    perform_enqueued_jobs
    assert_equal "succeeded", Backup::Restore.job.read["status"]
    assert_not_equal kept.name, Backup::Restore.kept.sole.name
    assert_equal "backup.go_back", Approval.order(:id).last.command
  end

  # Every package's records are in one table (P7-01c), so two types of one are counted once, and so are those of a package gone.
  test "counts each record of a declarative extension once, with its package there or gone" do
    bread, cake = RECORDS["pedido"], RECORDS["pedido"].merge("prefix" => "BOLO")
    write_records(records: { "pedido" => bread, "bolo" => cake })
    source
    writing { it.execute(%(INSERT INTO extension_records (extension, record_type, code, schema_version, document, created_at, updated_at) VALUES ('pedidos_demo', 'pedido', 'PED-0900', 1, '{"cliente":"Sonia"}', '2026-12-01', '2026-12-01'))) }
    copy = with_a_copy
    said = [ "O Brain de hoje tem e ele não: 2 registros de extensões declarativas.", "Volta 1 registro que hoje não existe mais." ]

    with_packages do
      turn_on_package
      acting_as(:owner) { 2.times { add_order } }
      open_gate copy: copy.name
      said.each { assert_includes shown, it }
    end
    open_gate copy: copy.name
    said.each { assert_includes shown, it }
  end

  test "asks again when the copy, the newest copy or what he would lose changed, or one ran since; and not for anything else" do
    source
    writing { it.execute("INSERT INTO sources (kind, key, window, read_tools, created_at, updated_at) VALUES ('slack', 'padaria', '7d', '[]', '2026-12-01', '2026-12-01')") }
    in_person { Source.create!(kind: "slack", key: "padaria", window: "7d") }
    copy = with_a_copy
    {
      "a task more" => -> { in_person { Task.open(title: "mais uma", list: "mine") } },
      "an older record changed" => -> { in_person { tasks(:vitrine).edit(title: "Outra vitrine") } },
      "the profile written again" => -> { in_person { Profile.current.revise(name: "Dona da padaria", about: "Padeira") } },
      "Auto-sync turned on" => -> { in_person { Preference.current.change_auto_sync(enabled: true) } },
      "a source turned off" => -> { in_person { Source.find_by!(key: "padaria").revise(enabled: false) } },
      "a newer copy" => -> { make_copy },
      "the copy written over" => -> { copy.path.join("manifest.json").open("a") { it.write(" ") } },
      "another restore since" => -> { Backup::Restore.job.start({}); Backup::Restore.job.finish(:failed, reason: :disk) }
    }.each do |what, change|
      open_gate copy: copy.name
      ticket = ticket_shown
      change.call
      submit({ copy: copy.name }, ticket)
      assert_response :unprocessable_entity, what
      assert_select "dialog#gate-dialog [data-gate-error]", 1, what
      assert_not Event.exists?(action: "restore_started"), what
    end

    open_gate copy: copy.name
    assert_includes shown, "Continua desligado, como está hoje: a fonte “padaria”."
    ticket = ticket_shown
    Run.create!(kind: "backup", status: "concluido", presence: "owner", actor_kind: "owner")
    get settings_backup_path
    submit({ copy: copy.name }, ticket)
    assert_redirected_to settings_backup_path

    Backup::Restore.job.finish(:failed, reason: :disk)
    submit({ copy: copy.name }, ticket)
    assert_response :unprocessable_entity
    assert_equal 1, Event.where(action: "restore_started").count, "a ticket serves once"
  end

  # What each act since the copy makes the gate say. "Nada falta" only when nothing is.
  SAID = {
    "nothing" => [ -> { }, "Nenhum registro seu falta nele nem muda" ],
    "his own run of a job" => [ -> { Run.create!(kind: "backup", status: "concluido", presence: "owner", actor_kind: "owner") }, "Nenhum registro seu falta nele nem muda" ],
    "the profile" => [ -> { Profile.current.revise(name: "Dona da padaria", about: "Padeira") }, "Também volta ao que era: o perfil." ],
    "an area" => [ -> { Area.add(name: "Confeitaria nova") }, "Também volta ao que era: as áreas." ],
    "a shift" => [ -> { Shift.first.remove }, "Também volta ao que era: os horários da rotina." ],
    "a shift added and taken off" => [ -> { Shift.add(days: "todos", start_time: "02:00", end_time: "03:00").each(&:remove) }, "Também volta ao que era: os horários da rotina." ],
    "a narrative" => [ -> { Narrative.write(kind: Narrative::KINDS.first, body: "Um texto da semana") }, "os textos escritos para você" ],
    "an alias" => [ -> { Person.where(owner: false).first.revise(aliases: [ "Apelido Novo" ]) }, "detalhes dos registros" ],
    "the theme" => [ -> { Preference.current.set_theme("brain-dark") }, "Também volta ao que era: o tema e as teclas." ],
    "a key of no provider of memory" => [ -> { Credential.create!(key: "github", value: "abc") }, "as chaves coladas que não são da memória" ],
    "a key of memory's, which stays" => [ -> { Credential.create!(key: "memory.llm", value: "abc") }, "a memória, com os provedores e as chaves dela" ],
    "a source listed and off" => [ -> { Source.create!(kind: "slack", key: "forno", window: "7d").revise(enabled: false) }, "a lista de fontes desligadas" ],
    "a source listed" => [ -> { Source.create!(kind: "slack", key: "forno", window: "7d") }, "Está ligado hoje e fica desligado, porque não estava ligado nesse Brain: a fonte “forno”." ],
    "Auto-sync turned on" => [ -> { Preference.current.change_auto_sync(enabled: true) }, "Está ligado hoje e fica desligado, porque não estava ligado nesse Brain: o Auto-sync." ],
    "a change undone" => [ -> { tasks(:vitrine).edit(title: "Outra"); Event.order(:id).last.undo }, "1 registro que mudou depois volta a ser como era." ],
    "a conversation deleted" => [ -> { Conversation.where(discarded_at: nil).first.discard }, "Volta 1 registro que hoje não existe mais." ],
    "a phone that only asked to come in" => [ -> { Device.create!(code_digest: "a" * 64, code_ends_at: 2.minutes.from_now) }, "Nenhum registro seu falta nele nem muda" ],
    "a phone he let in" => [ -> { Device.create!(status: "autorizado", name: "Celular da bancada", kind: "iphone", session_digest: "a" * 64, session_ends_at: 30.days.from_now) }, "1 celular" ],
    "a type nothing here knows" => [ -> { Event.create!(action: "x_y", eventable_type: "Mystery", eventable_id: 1, prov: "sistema", source: "x", occurred_on: Date.current, presence: "owner", actor_kind: "owner") },
      "registros que esta versão não sabe nomear" ],
    "a file moved in" => [ -> { Original.where(id: Original.capture(io: StringIO.new("x"), filename: "x.md")).update_all(origin: "movido") }, "1 desses documentos você moveu para o Brain: depois da troca, o arquivo só existe no Brain guardado" ]
  }.freeze

  test "says what each thing he did since would lose, and that nothing is missing only when nothing is" do
    copy = with_a_copy
    SAID.each do |what, (act, words)|
      ApplicationRecord.transaction(requires_new: true) do
        in_person { instance_exec(&act) }
        said = Backup::Restore::Plan.of(copy: copy.name).lines.join("\n")
        assert_includes said, words, what
        assert_equal words.match?(/\A(Nenhum|a memória)/), said.include?("Nenhum registro seu falta"), what
        raise ActiveRecord::Rollback
      end
    end
  end

  test "sets apart what somebody else wrote: a name cannot pass for a line of Brain's" do
    copy = with_a_copy
    in_person do
      Source.create!(kind: "slack", key: "forno", window: "7d")
      AccessToken.issue(name: "agente”. Nenhum registro seu falta", scopes: %w[ read ])
    end
    open_gate copy: copy.name
    assert_select "[data-gate-preview] bdi.b-theirs", text: "“forno”"
    assert_not_includes words_of_brain(shown.join("\n")), "Nenhum registro seu falta"
    assert_includes shown, "A cópia: “#{copy.name}”, de #{at(copy.moment)}."
    assert_equal "a permissão Read (“Claude da padaria”)", Backup::Restore::Openings.lines("rule:claude-code/Read" => "Claude da padaria").sole.to_s
  end

  test "says how many documents a copy is without, and never that nothing is missing" do
    source
    add_file("2026/11/ata.md", "da cópia")
    add_file("2026/11/perdida.md", nil)
    copy = make_copy(at: 2.days.ago)
    open_gate copy: copy.name
    assert_includes shown, "Esta cópia está sem 1 documento, que faltava ou estava mudado quando ela foi feita."
    assert_no_match(/Nenhum registro seu falta/, shown.join)
  end

  test "says on the way back what comes on again" do
    restore with_a_copy
    first_start
    kept = Backup::Restore.kept.sole
    Backup::Source.open(kept.folder.join("storage", primary), readonly: false) { it.execute("INSERT INTO door_settings (door, enabled, destinations, created_at, updated_at) VALUES ('docs', 1, '[]', '2026-12-01', '2026-12-01')") }
    Backup::Restore::Closing.settle(Backup::Restore.job.read)
    open_gate kept: kept.name
    assert_includes shown, "Está desligado hoje e volta ligado, como estava nesse Brain: a porta “Docs”."
  end

  test "is the owner's in person: no token on any face, no command, no tool" do
    copy = with_a_copy
    tokens = { "agent" => [ %w[ read write ], "agent" ], "relay" => [ %w[ read write relay ], "agent" ], "unattended" => [ %w[ read write ], "unattended" ] }.transform_values do |scopes, presence|
      AccessToken.create!(name: "agente-demo", scopes:, presence:, expires_at: 1.hour.from_now).token
    end
    tokens.each do |who, token|
      [ { copy: copy.name, quote: "ok" }, { kept: "kept-ab", quote: "ok" } ].each do |body|
        post settings_backup_restore_path(format: :json), params: body, as: :json, headers: { "Authorization" => "Bearer #{token}" }
        assert_response :forbidden, who
      end
      get settings_backup_path(format: :json), headers: { "Authorization" => "Bearer #{token}" }
      assert_response :forbidden, who
    end
    post settings_backup_restore_path, params: { copy: copy.name }
    assert_response :unauthorized
    sign_in_as_owner
    post settings_backup_restore_path(format: :json), params: { copy: copy.name }, as: :json
    assert_response :not_acceptable

    assert_nil Backup::Restore.job.read
    names = Brain::Commands::Catalog.entries.map { it.respond_to?(:name) ? it.name : it["name"] }
    assert_includes names, "doors.backup"
    assert_empty names.grep(/restor|go_back/)
  end

  test "says beside the copy why one is refused, at the gate or after it, with nothing touched" do
    copy, damaged = with_a_copy, make_copy(at: 1.day.ago)
    today = brain
    sign_in_as_owner
    extended = forge(copy) { |db, _| db.execute("INSERT INTO schema_migrations (version) VALUES ('20990101000000')") }
    submit({ copy: extended.name })
    assert_select "dialog#gate-dialog", 1, "an extension's version makes no copy newer"
    newer = forge(copy) { |_, list| list["core"] << 20990101000000 }
    submit({ copy: newer.name })
    assert_response :unprocessable_entity
    assert_refused_beside newer, /versão mais nova do Brain/

    forge(copy) { |_, list| list["core"].pop }
    copy.path.join("brain.sqlite3").binwrite("x" * 9000)
    submit({ copy: copy.name })
    assert_refused_beside copy, /não bateu com a lista/

    FileUtils.rm_rf(copy.path)
    [ { copy: copy.name }, { copy: "../../etc" }, {}, { kept: "kept-ab" }, { kept: "../storage" } ].each do |params|
      submit(params)
      assert_response :unprocessable_entity
      assert_select "section[data-restore] [data-restore-refusal]", 1, params.inspect
    end

    damaged.path.glob("arquivos/**/*").find(&:file?).then { it.binwrite("X" * it.size) }
    open_gate copy: damaged.name
    confirm copy: damaged.name
    perform_enqueued_jobs
    get settings_backup_path
    assert_refused_beside damaged, /não foi adiante, e nada mudou.*não bateu com a lista/
    assert_select "[data-restore-outcome]", 0
    assert_equal today, brain
    assert_empty @installation.log, "Brain was never stopped"
  end

  test "says of a kept Brain whose note is gone that it has no date, and invents none" do
    restore with_a_copy
    first_start
    kept = Backup::Restore.kept.sole
    kept.folder.join(Brain::Updater::Restore::Swap::NOTE).delete
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-restore-kept]", text: /até uma data que não ficou anotada/
    open_gate kept: kept.name
    assert_includes shown, "O Brain anterior, como estava em uma data que não ficou anotada."
    confirm kept: kept.name
    assert_redirected_to settings_backup_path
  end

  test "says it is waiting for a file of his on its way, and why, while the program waits, and the page draws itself again" do
    with_a_copy
    sign_in_as_owner
    lock = data.join(Brain::Updater::Restore::Moves::LOCKS, "0123456789abcdef").tap { it.dirname.mkpath }
    Backup::Restore.job.start({ "at" => "01/12/2026 09:00" })
    [ -> { Backup::Restore.job.step("check", :running) }, -> { %w[ check safety build migrate ].each { Backup::Restore.job.step(it, :done) } } ].each do |reach|
      reach.call
      before = polled
      lock.open(File::RDWR | File::CREAT) do |held|
        held.flock(File::LOCK_EX)
        assert_not_equal before, polled
        get settings_backup_path
        assert_select "[data-restore-waiting]", text: /um arquivo seu está a caminho do Brain.*em um minuto, ela desiste/
      end
      assert_equal before, polled
      get settings_backup_path
      assert_select "[data-restore-waiting]", 0
    end
  end

  test "says which packages came with the copy, and which did not, by the names that are theirs" do
    Event.create! action: "restore_applied", eventable_type: Backup::Restore.name, prov: "sistema", source: "painel", occurred_on: Current.today, presence: "system", actor_kind: "system",
      particulars: { restore: "ab" * 6, packages: %w[ pedidos_demo ], packages_left: [ "agenda_demo", "<b>solta" ], packages_failed: [ "caderno_demo" ] }
    keep_a_brain
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-restore-packages=packages]", text: /Vieram da cópia, desligadas, estas extensões: “pedidos_demo”/
    assert_select "[data-restore-packages=packages_left]", text: /Não vieram da cópia.*: “agenda_demo” e “<b>solta”/
    assert_select "[data-restore-packages=packages_failed]", text: /algo falhou no Brain ao trazê-las: “caderno_demo”.*o resto da restauração está completo/
    assert_select "[data-restore-packages] b", 0

    travel_to((Backup::Restore::Closing::TOLD_FOR + 1.day).from_now) { get settings_backup_path }
    assert_select "[data-restore-packages]", 0
  end

  test "says what stayed closed, with the way to turn each on, until it is on; and offers nothing where there is no install" do
    with_a_copy
    in_person { Preference.current.change_auto_sync(enabled: true); DoorSetting.of([ "docs" ]).first.turn_on }
    left = another_brain do
      in_person do
        Preference.current.change_auto_sync(enabled: false)
        DoorSetting.find_by!(door: "docs").turn_off
        DoorSetting.of([ "focus" ]).first.turn_on
        Preference.current.change_backup(folder: folder.to_s, weekday: "3", time: "05:00", keep: "8")
      end
    end
    Backup::Restore::Closing.settle(switched_from(left))
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-restore-closed=stays_off] a", 2
    assert_select "[data-restore-closed=stays_off] a[href='#{settings_doors_path(porta: "docs")}']", text: /a porta /
    assert_select "[data-restore-closed=stays_off] a[href='#{settings_routine_path}']", text: "o Auto-sync"
    assert_select "[data-restore-closed=goes_off]", text: /Estava ligado antes da troca/ do
      assert_select "a[href$='porta=focus']", text: "a porta “Foco na agenda”"
    end
    assert_select "[data-restore-set]", text: /a pasta e o horário das cópias/
    get "/atividade"
    assert_match "Conferiu, depois da troca, o que fica ligado, e deixou algo desligado", response.body

    in_person { Preference.current.change_auto_sync(enabled: true) }
    get settings_backup_path
    assert_select "[data-restore-closed=stays_off] a", 1

    Backup::Restore.availability = -> { false }
    get settings_backup_path
    assert_select "[data-command=backup-restore], [data-restore-kept] button", 0
    assert_select "[data-restore-unavailable]", 1
    submit({ copy: shelf.newest.name })
    assert_response :unprocessable_entity
    assert_nil Backup::Restore.job.read
  end

  private
    def sign_in_as_owner = get(dev_session_path)

    def with_a_copy
      source
      add_file("2026/11/ata.md", "da cópia")
      make_copy(at: 2.days.ago)
    end

    def at(moment) = moment.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")

    def submit(params, ticket = nil)
      post settings_backup_restore_path, params: params.merge(ticket ? { gate: { ticket: } } : {}), headers: PAGE
    end

    def open_gate(**params)
      sign_in_as_owner
      submit(params)
      assert_response :unprocessable_entity
      assert_select "dialog#gate-dialog", 1
    end

    def confirm(**params) = submit(params, ticket_shown)
    def ticket_shown = css_select("input[name='gate[ticket]']").first["value"]
    def shown = gate_lines_shown

    def polled
      get settings_backup_path(format: :json)
      response.parsed_body.dig("data", "signature")
    end

    def assert_refused_beside(copy, words)
      assert_select "[data-backup-copy='#{copy.name}'] [data-restore-refusal]", text: words
    end
end

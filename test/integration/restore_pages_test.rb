require "test_helper"

# "Restaurar…" and "Voltar para a anterior" on Configurações › Backup (P6-05c; spec/06 §6; the owner's pick B of `cfg-backup`): the
# gate that says what they do and binds it, who may, the live job through the restart, and how it ended.
class RestorePagesTest < ActionDispatch::IntegrationTest
  include Restoring

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/configuracoes/backup" }.freeze

  test "says before he confirms what goes, what stays closed and what follows, then restores, tells it, and goes back" do
    copy = with_a_copy
    in_person do
      [ "Ligar para o moinho", "Pintar o portão" ].each { Task.open(title: it, list: "mine") }
      tasks(:vitrine).edit(title: "Outra vitrine")
      AccessToken.issue(name: "agente-demo", scopes: %w[ read ])
    end

    open_gate copy: copy.name
    assert_includes shown, "A cópia: #{copy.name}, de #{at(copy.moment)}."
    assert_includes shown, "O Brain de hoje tem e ele não: 2 tarefas."
    assert_includes shown, "1 registro que mudou depois volta a ser como era."
    assert_match(/Estes agentes ele não conhece.*agente-demo/, shown.join("\n"))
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

    get settings_backup_path
    assert_select "[data-restore=done] [data-restore-outcome]", text: /Este Brain é o de #{at(copy.moment)}.*continua guardado inteiro/m
    kept = Backup::Restore.kept.sole
    assert_select "[data-restore-kept='#{kept.name}']", text: /até #{at(kept.moment)}. Ocupa \d/ do
      assert_select "button[data-command=restore-back][aria-keyshortcuts=v]", text: "Voltar para a anterior"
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

  test "asks again when the copy, the newest copy or what he would lose changed, or one ran since; and not for anything else" do
    source
    writing { it.execute("INSERT INTO sources (kind, key, window, read_tools, created_at, updated_at) VALUES ('slack', 'padaria', '7d', '[]', '2026-12-01', '2026-12-01')") }
    in_person { Source.add(kind: "slack", key: "padaria") }
    copy = with_a_copy
    {
      "a task more" => -> { in_person { Task.open(title: "mais uma", list: "mine") } },
      "an older record changed" => -> { in_person { tasks(:vitrine).edit(title: "Outra vitrine") } },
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
    assert_includes shown, I18n.t("restores.gate.stays_closed", what: "a fonte padaria")
    ticket = ticket_shown
    in_person { Preference.current.set_theme("brain-dark") }
    get settings_backup_path
    submit({ copy: copy.name }, ticket)
    assert_redirected_to settings_backup_path

    Backup::Restore.job.finish(:failed, reason: :disk)
    submit({ copy: copy.name }, ticket)
    assert_response :unprocessable_entity
    assert_equal 1, Event.where(action: "restore_started").count, "a ticket serves once"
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
    Backup::Restore.job.start({ "at" => "01/12/2026 09:00" })
    %w[ check safety build migrate ].each { Backup::Restore.job.step(it, :done) }
    before = polled
    lock = data.join(Brain::Updater::Restore::Moves::LOCKS, "0123456789abcdef").tap { it.dirname.mkpath }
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

  test "says what stayed closed, with the way to turn each on, until it is on; and offers nothing where there is no install" do
    with_a_copy
    in_person { Preference.current.change_auto_sync(enabled: true); DoorSetting.of([ "exports" ]).first.turn_on }
    left = another_brain { in_person { Preference.current.change_auto_sync(enabled: false); DoorSetting.find_by!(door: "exports").turn_off; Preference.current.change_backup(folder: folder.to_s, weekday: "3", time: "05:00", keep: "8") } }
    Backup::Restore::Closing.settle(switched_from(left))
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-restore-closed] a", 2
    assert_select "[data-restore-settings-kept]", 1
    assert_select "[data-restore-closed] a[href='#{settings_doors_path(porta: "exports")}']", text: /A porta /
    assert_select "[data-restore-closed] a[href='#{settings_routine_path}']", text: "O Auto-sync"
    get "/atividade"
    assert_match "Manteve desligado, depois da troca, o que você tinha desligado", response.body

    in_person { Preference.current.change_auto_sync(enabled: true) }
    get settings_backup_path
    assert_select "[data-restore-closed] a", 1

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
    def shown = css_select("[data-gate-preview]").first.text.split("\n")

    def polled
      get settings_backup_path(format: :json)
      response.parsed_body.dig("data", "signature")
    end

    def assert_refused_beside(copy, words)
      assert_select "[data-backup-copy='#{copy.name}'] [data-restore-refusal]", text: words
    end
end

require "test_helper"

# "Apagar de vez…" on Configurações › Backup (P6-05d; spec/06 §6): what the gate says before he types, who may, and what is told.
class LettingGoPagesTest < ActionDispatch::IntegrationTest
  include DiskFixtures, MachineZone, GateLines, Restoring, KeptBrain

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/configuracoes/backup" }.freeze

  test "says the date, the size, what is lost and that it is for good, before the field he types in; then it goes, and the page says so" do
    restore other_copy
    first_start
    kept, state = Backup::Restore.kept.sole, Backup::Restore.job.read
    moment = kept.moment
    safety = state.dig("plan", "safety")
    write_in(kept.folder) { |db| 2.times { |n| db.execute_batch("CREATE TEMP TABLE mais AS SELECT * FROM tasks LIMIT 1; UPDATE mais SET id = 990#{n}, code = 'TASK-990#{n}', title = 'Só nele', created_at = '2026-12-19'; INSERT INTO tasks SELECT * FROM mais; DROP TABLE mais") } }
    open_gate kept.name
    assert_select "dialog#gate-dialog[data-gate=typed_consent]"
    dialog = css_select("dialog#gate-dialog").text.squish
    order = [ "que estava aqui até #{at(moment)}: #{ActiveSupport::NumberHelper.number_to_human_size(size_of(kept.folder))}, em", "Isso não pode ser desfeito", "Digite ok para confirmar" ].map { dialog.index(it) }
    assert_not_includes order, nil, dialog
    assert_equal order.sort, order, dialog
    assert_match(/Só existe nele, e não no Brain de hoje: 2 tarefas/, shown.join)
    assert_includes shown.join, "A cópia “#{safety}”"
    assert_select "[data-gate-warning]", 0

    ticket = ticket_shown
    [ nil, "", "OK", "sim", "ok\u00A0" ].each do |typed|
      let_go(kept.name, ticket, typed)
      assert_response :unprocessable_entity, typed.inspect
      assert_select "[data-gate-error=typed]", 1, typed.inspect
    end
    assert_predicate kept.folder, :directory?

    let_go(kept.name, ticket, "ok")
    assert_redirected_to settings_backup_path
    follow_redirect!
    assert_select "[data-restore-left]", text: /ainda tem \d+ arquivos no disco.*apaga sozinho o que falta e, se o disco recusar, tenta de novo/
    event = Event.where(action: "restore_kept_deleted").sole
    assert_equal [ "backup.let_go", safety ], [ Approval.where(approvable: event).sole.command, event.particulars["safety"] ]

    perform_enqueued_jobs
    get settings_backup_path
    assert_select "[data-restore-left], [data-restore-kept], [data-command=restore-back]", 0
    assert_select "[data-restore-outcome]", text: /O que estava aqui antes não está mais guardado/
    assert_no_broken_text
    get "/atividade"
    assert_match "apagar de vez o Brain guardado até #{at(moment)}", response.body

    let_go(kept.name, ticket, "ok")
    assert_response :unprocessable_entity
    assert_select "section[data-restore] [data-restore-refusal]", text: I18n.t("restores.refusals.kept_gone")
    assert_equal 1, Event.where(action: "restore_kept_deleted").count
  end

  test "asks again when what he read is no longer so, and a ticket is for one Brain" do
    kept, other = keep_a_brain, keep_a_brain
    { "a file more" => -> { kept.join("files/nova.md").write("nova") }, "a task of today gone from it" => -> { in_person { Task.open(title: "nova", list: "mine") } ; write_in(kept) { it.execute("DELETE FROM tasks") } } }.each do |what, change|
      open_gate kept.basename.to_s
      ticket = ticket_shown
      change.call
      let_go(kept.basename.to_s, ticket, "ok")
      assert_response :unprocessable_entity, what
      assert_select "dialog#gate-dialog [data-gate-error]", 1, what
    end
    open_gate kept.basename.to_s
    let_go(other.basename.to_s, ticket_shown, "ok")
    assert_select "dialog#gate-dialog [data-gate-error]", 1
    assert_equal 2, Backup::Restore.kept.size
    assert_not Event.exists?(action: "restore_kept_deleted")
  end

  test "reads what is lost before the gate takes the database's one write lock" do
    kept = keep_a_brain
    open_gate kept.basename.to_s
    ticket, held = ticket_shown, []
    outside = ApplicationRecord.connection.open_transactions
    just_before(Backup::Restore::LettingGo::Comparison, :new) { held << ApplicationRecord.connection.open_transactions }
    let_go(kept.basename.to_s, ticket, "ok")
    assert_redirected_to settings_backup_path
    assert_equal [ outside ], held
  end

  test "keeps the folder whole when the approval is refused after it was set aside" do
    kept = keep_a_brain
    before = everything(kept)
    open_gate kept.basename.to_s
    granted = Approval.method(:grant)
    Approval.define_singleton_method(:grant) { |*, **| raise Brain::Error::GateRequired, "usado" }
    let_go(kept.basename.to_s, ticket_shown, "ok")
    assert_response :unprocessable_entity
    assert_equal before, everything(kept)
    assert_not Event.exists?(action: "restore_kept_deleted")
  ensure
    Approval.define_singleton_method(:grant, granted) if granted
  end

  test "warns when it knows of no copy, when it cannot read it, and when it did not read it all" do
    kept = keep_a_brain
    open_gate kept.basename.to_s
    assert_select "[data-gate-warning]", text: /não achou, na pasta de backup, uma cópia completa dele/
    assert_includes shown.join, "Não foram comparados: o índice de busca"
    assert_includes shown.join, "2 arquivos dele não estão, no mesmo lugar, no Brain de hoje."

    leave_a_log(kept) { it.execute("DELETE FROM task_notes") }
    2.times do
      open_gate kept.basename.to_s
      assert_select "[data-gate-warning]", text: /tem uma parte que o Brain não leu/
    end
    let_go(kept.basename.to_s, ticket_shown, "ok")
    assert_redirected_to settings_backup_path, "its own look does not ask again"

    kept = keep_a_brain
    kept.join("storage", primary).binwrite("x" * 9000)
    open_gate kept.basename.to_s
    assert_select "[data-gate-warning]", text: /não consegue ler até o fim o banco de dados dele/
    assert_not_includes shown.join, I18n.t("restores.gate.let_go_same")
    assert_includes shown.join, "2 arquivos dele não estão"
  end

  test "is the owner's in person: no token on any face, no JSON of his, no command, no tool" do
    kept = keep_a_brain
    before = everything(restores)
    { "agent" => [ %w[ read write ], "agent" ], "relay" => [ %w[ read write relay ], "agent" ], "unattended" => [ %w[ read write ], "unattended" ] }.each do |who, (scopes, presence)|
      token = AccessToken.create!(name: "agente-demo", scopes:, presence:, expires_at: 1.hour.from_now).token
      [ false, true ].each do |signed_in|
        signed_in ? sign_in_as_owner : reset!
        delete settings_backup_restore_path(format: :json), params: { kept: kept.basename.to_s, quote: "ok", gate: { typed: "ok" } }, as: :json, headers: { "Authorization" => "Bearer #{token}" }
        assert_response :forbidden, who
      end
    end
    reset!
    delete settings_backup_restore_path, params: { kept: kept.basename.to_s }
    assert_response :unauthorized
    sign_in_as_owner
    delete settings_backup_restore_path(format: :json), params: { kept: kept.basename.to_s }, as: :json
    assert_response :not_acceptable
    assert_equal before, everything(restores)
    assert_empty Brain::Commands::Catalog.entries.map(&:name).grep(/let_go|kept/)
  end

  test "offers it on each kept Brain that has a name of the engine's, asks nothing of the folder to draw the page, and is off while a restore runs" do
    kept = keep_a_brain
    kept.dirname.join("kept-ab12").tap { |odd| FileUtils.cp_r(kept, odd) }
    sign_in_as_owner
    looks = 0
    counting = Module.new { define_method(:seal) { looks += 1; super() } }
    Backup::Restore::LettingGo::Proof.prepend(counting)
    get settings_backup_path
    assert_equal 0, looks
    assert_select "[data-restore-kept]", 2
    assert_select "[data-command=restore-let-go][data-row-key=x]:not([disabled])", 1
    assert_select "[data-restore-kept='#{kept.basename}'] [data-command=restore-let-go]", text: "Apagar de vez…"

    Run.create!(kind: "backup", status: "na-fila", presence: "owner", actor_kind: "owner")
    get settings_backup_path
    assert_select "[data-command=restore-let-go][disabled]", 1
    Run.where(kind: "backup").update_all(status: "concluido")
    open_gate kept.basename.to_s
    ticket = ticket_shown
    Backup::Restore.availability = -> { false }
    get settings_backup_path
    assert_select "[data-command=restore-let-go]", 0
    let_go(kept.basename.to_s, ticket, "ok")
    assert_select "[data-restore-refusal]", text: I18n.t("restores.refusals.unavailable")
    assert_predicate kept, :directory?
  end

  private
    def sign_in_as_owner = get(dev_session_path)

    def open_gate(name)
      sign_in_as_owner
      let_go(name, nil, nil)
      assert_response :unprocessable_entity
      assert_select "dialog#gate-dialog", 1
    end

    def let_go(name, ticket, typed)
      delete settings_backup_restore_path, params: { kept: name, gate: { ticket:, typed: }.compact.presence }.compact, headers: PAGE
    end

    def ticket_shown = css_select("input[name='gate[ticket]']").first["value"]
    def shown = gate_lines_shown
    def size_of(folder) = folder.find.sum { it.lstat.file? ? it.lstat.size : 0 }

    # His kept database, changed as nothing of Brain's does.
    def write_in(kept, &) = Backup::Source.open(kept.join("storage", primary), readonly: false, &)
end

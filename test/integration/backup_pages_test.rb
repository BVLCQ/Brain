require "test_helper"

# Configurações › Backup (P6-05a; spec/06 §6; the owner's pick B of `cfg-backup`): the last copy first, the folder and the
# schedule his alone, a copy on demand for him and for an agent relaying him, on both faces.
class BackupPagesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, BackupWorkspace

  TOKENS = {
    "escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "noturno" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  setup { @machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new }

  teardown do
    Health::Checks.machine.remove
    Health::Checks.machine = @machine
  end

  test "says there is none yet, that the weekly one is off and where to turn it on, and what a copy holds" do
    sign_in_as_owner
    get settings_backup_path

    assert_response :success
    assert_select "[data-backup-last]", text: /Nenhum ainda/
    assert_select "[data-backup-weekly=off] a[aria-keyshortcuts=l][href='#{settings_doors_path(porta: "backup")}']", text: "Ligar em Portas"
    assert_select "button[aria-keyshortcuts=b][data-command=backup][type=submit]:not([disabled])", text: "Fazer o primeiro backup"
    assert_select "details[data-backup-settings]:not([open]) form[data-backup-form] input[name='backup[folder]'][value='#{Backup::Folder.current}']"
    assert_select "[data-backup-contents]", text: /em outro, você cola as chaves de novo/
    assert_select "[data-backup-contents]", text: /quem abrir a pasta lê seus documentos/
    assert_select "section[aria-labelledby=backup-copies]", text: /Nenhuma cópia ainda/
  end

  test "makes a copy on the owner's click, follows it on the page, and lists it with Mostrar na pasta" do
    sign_in_as_owner
    post settings_backup_copies_path
    assert_redirected_to settings_backup_path
    assert_equal "O backup começou. Pode continuar usando o Brain.", flash[:notice]

    get settings_backup_path
    assert_select "button[data-command=backup][disabled]", 1, "one at a time"
    assert_select "ol.steps li", 7
    post settings_backup_copies_path
    assert_equal I18n.t("backups.refusals.running"), flash[:alert]

    Backup.last_run.execute_now
    name = Backup::Shelf.new.newest.name
    get settings_backup_path
    assert_select "[data-backup-last]", text: /Hoje/
    assert_select "[data-backup-copy='#{name}']", 1 do
      assert_select "[data-backup-state]", 1
      assert_select "form[action='#{settings_backup_reveal_path}'] input[name=name][value='#{name}']", 1
      assert_select "button[aria-label='Mostrar na pasta: #{name}']", 1
    end
    assert_select "button[data-command=backup]:not([disabled])", text: "Fazer backup agora"
    assert_select "h2", text: "Cópias guardadas (1 de 8)"
  end

  test "saves the folder, the day, the time and how many, and says beside the field what is wrong, keeping what was typed" do
    sign_in_as_owner
    patch settings_backup_path, params: { backup: { folder: folder.to_s, weekday: "3", time: "12:30", keep: "4" } }
    assert_redirected_to settings_backup_path
    assert_equal [ folder.to_s, 3, "12:30", 4 ], Backup::Settings.current.then { [ it.folder, it.weekday, it.time, it.keep ] }

    patch settings_backup_path, params: { backup: { folder: "copias<b>", weekday: "5", time: "13:00", keep: "8" } }
    assert_response :unprocessable_entity
    assert_select "details[data-backup-settings][open]" do
      assert_select "[data-backup-refusal]", text: I18n.t("backups.refusals.folder_relative")
      assert_select "input[name='backup[folder]'][value='copias<b>'][aria-invalid=true]"
      assert_select "select[name='backup[weekday]'] option[selected]", text: "sexta"
    end
    assert_equal folder.to_s, Backup::Settings.current.folder

    patch settings_backup_path, params: { backup: { folder: "" } }
    assert_response :unprocessable_entity
    patch settings_backup_path, params: {}
    assert_response :bad_request
  end

  test "keeps the folder from every token, whatever it says, on either face" do
    before = Backup::Settings.current.state
    %w[ relay escrita noturno ].each do |token|
      [ "/configuracoes/backup", "/configuracoes/backup.json" ].each do |path|
        as_token(token, :patch, path, { backup: { folder: @workspace.to_s, weekday: "1", time: "01:00", keep: "4" }, quote: "pode mudar a pasta" })
        assert_not response.successful?, "#{token} #{path}"
      end
      as_token(token, :post, "/configuracoes/backup/mostrar.json", { name: "brain-backup-2026-12-20-030000", quote: "mostre" })
      assert_not response.successful?, token
    end
    assert_equal before, Backup::Settings.current.state
  end

  test "makes one for an agent relaying the owner, and refuses an agent alone, an unattended run, and any path" do
    as_token("relay", :post, "/configuracoes/backup/copias.json", { quote: "faz um backup agora" })
    assert_response :created
    assert_equal "na-fila", response.parsed_body.dig("data", "run", "state")
    assert_not_includes response.body, Backup::Folder.current.to_s
    acting_as(:owner) { Backup.active_run.cancel }

    as_token("escrita", :post, "/configuracoes/backup/copias.json", {})
    assert_equal "gate_required", response.parsed_body.dig("error", "code")
    as_token("noturno", :post, "/configuracoes/backup/copias.json", {})
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    as_token("relay", :post, "/configuracoes/backup/copias.json", { quote: "faz um backup", folder: @workspace.to_s })
    assert_equal "usage", response.parsed_body.dig("error", "code")
    assert_nil Backup.active_run
  end

  test "shows only a copy that is in the folder" do
    calls = []
    launcher, Original::InFolder.launcher = Original::InFolder.launcher, ->(command) { calls << command }
    sign_in_as_owner
    acting_as(:owner) { Backup.start_now }.execute_now
    copy = Backup::Shelf.new.newest

    post settings_backup_reveal_path, params: { name: copy.name }
    assert_equal I18n.t("backups.reveal.shown"), flash[:notice]
    assert_match folder_of(copy), calls.sole.last
    [ "../..", "/etc", "", copy.path.to_s ].each do |name|
      post settings_backup_reveal_path, params: { name: }
      assert_equal I18n.t("backups.reveal.gone"), flash[:alert], name
    end
    assert_equal 1, calls.size
  ensure
    Original::InFolder.launcher = launcher
  end

  test "says a late copy, a folder that is gone and a synced one, on the page, on Saúde and on Visão geral" do
    source
    choose folder
    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    make_copy(at: 9.days.ago)
    sign_in_as_owner

    get settings_backup_path
    assert_select "[data-backup-late]", text: "atrasado"
    assert_select "[data-backup-last]", text: /Há 9 dias/
    assert_equal %w[ aviso late ], standing_on_health
    assert_match "há 9 dias", overview_line.summary

    folder.path.rename(@workspace.join("outra"))
    get settings_backup_path
    assert_response :success
    assert_select "[data-backup-folder-problem]", text: I18n.t("backups.refusals.folder_missing")
    assert_equal %w[ aviso folder ], standing_on_health
    assert_equal "aviso", overview_line.level

    choose @workspace.join("Google Drive/Brain").tap(&:mkpath)
    get settings_backup_path
    assert_select "[data-backup-synced]", text: /conta do Google Drive/
  end

  test "says what stands with none, with one, and after one that stopped" do
    assert_equal %w[ ok off ], standing_on_health
    assert_equal "falta", overview_line.level

    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    assert_equal %w[ ok none ], standing_on_health

    acting_as(:owner) { Backup.start_now }.execute_now
    assert_equal %w[ ok ok ], standing_on_health
    assert_equal [ "ok", "último backup: hoje" ], [ overview_line.level, overview_line.summary ]

    travel 1.minute
    choose folder
    failed = acting_as(:owner) { Backup.start_now }
    folder.path.rmdir
    failed.execute_now
    assert_equal %w[ aviso failed ], standing_on_health
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-run-state=falhou]"
    assert_select "[data-step-message]", text: I18n.t("backups.refusals.folder_missing")
  end

  test "Auto-sync's step asks the weekly copy's own question" do
    step = -> { AutoSync::Steps.backup }
    assert_equal I18n.t("auto_sync.steps.backup.off"), assert_raises(Run::Skipped) { step.call }.message

    door = acting_as(:owner) { DoorSetting.new(door: "backup").tap(&:turn_on) }
    assert_match(/\AO próximo backup semanal é em \d\d\/\d\d 03:00\.\z/, assert_raises(Run::Skipped) { step.call }.message)

    door.update_columns(updated_at: 1.month.ago)
    Current.set(presence: "system") do
      assert_equal I18n.t("auto_sync.steps.backup.started"), step.call
      assert_equal I18n.t("auto_sync.steps.backup.running"), step.call
    end
    assert_equal Backup::WEEKLY, Backup.last_run.arguments["why"]
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def as_token(token, verb, path, body)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        process(verb, path, params: body.to_json, headers: { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" })
      end
    end

    def choose(path)
      acting_as(:owner) { Preference.current.arrange_backup({ "folder" => path.to_s, "weekday" => 7, "time" => "03:00", "keep" => 8 }) }
    end

    def folder_of(copy) = copy.path.dirname.to_s

    def standing_on_health = Health::Checks.backup.then { [ it.level, it.reason ] }

    def overview_line = Configurations::Overview.new.lines.find { it.setting.key == "backup" }
end

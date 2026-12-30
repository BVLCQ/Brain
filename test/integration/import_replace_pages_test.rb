require "test_helper"
require "support/importing"

# Importar do Brain 2 in a Brain that has records (P9-01c): the gate that says what leaves and how to go back, the live job followed
# from the report's page, and "Voltar para a anterior" on it.
class ImportReplacePagesTest < ActionDispatch::IntegrationTest
  include GateLines, Importing

  PAGE = "/configuracoes/instancia/importar"
  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1#{PAGE}" }.freeze

  setup { get dev_session_path }

  test "is not kept waiting by this Brain's memory being sent again, as nothing comes into it" do
    Run.create!(kind: "memory_rebuild", status: Run::STATUSES[:queued], presence: "owner", actor_kind: "owner", arguments: {})
    open_gate
    assert_equal I18n.t("imports.replace.replaces"), gate_lines_shown.first
  end

  test "says that all of it is replaced and how to go back, then makes it, follows it, reports it and offers the way back" do
    get PAGE
    assert_select "[data-import-replaces]", text: /Este fica guardado, e você pode voltar para ele/
    assert_select "[data-import-refused]", 0
    assert_select "[data-command=brain2-import][aria-keyshortcuts~='Control+Enter']", text: "Conferir e trocar"
    assert_select "[data-command=brain2-keys][aria-keyshortcuts=k]"
    assert_equal 1, css_select("#import-folder").size

    open_gate
    assert_equal I18n.t("imports.replace.replaces"), gate_lines_shown.first
    [ "Este Brain tem hoje, e o importado só vai ter o que também estiver no Brain 2: #{Task.count} tarefas", "Para voltar: antes da troca", "enquanto o novo é preparado fica no Brain guardado",
      "Pasta: “padaria”.", "9 eventos no histórico.", "Continuam como estão hoje: a sua entrada neste computador", "e a pasta, o dia, a hora e o número das cópias.", "Chega ligado, como estava no Brain 2: a fonte “slack-socios”." ].each { assert_includes shown, it }
    [ "só entra num Brain vazio", "não tem Desfazer", "já veio de uma importação" ].each { assert_not_includes shown, it }
    assert_nil Backup::Restore.job.read, "nothing before his yes"

    write_rows data.join("storage", primary), Restoring::OPENINGS
    confirm
    assert_redirected_to "#{PAGE}/relatorio"
    assert_equal [ "brain2.replace", "restore_started" ], Approval.order(:id).last.then { [ it.command, it.approvable.action ] }
    assert_empty Run.where(kind: Brain2::Import::KIND)

    get "#{PAGE}/relatorio"
    assert_select "[data-restore-job][data-controller=update-job] li[data-step]", 8
    assert_select "[data-import-none]", 0
    get PAGE
    assert_select "[data-command=brain2-import][disabled]"
    perform_enqueued_jobs
    first_start

    get "#{PAGE}/relatorio"
    kept = Backup::Restore.kept.sole
    assert_select "[data-import-replaced=done]", text: /importado do Brain 2/ do
      assert_select "[data-import-kept]", text: %r{até 14/12/2026 1[25]:00 está guardado inteiro}
      assert_select "button[data-command=restore-back][aria-keyshortcuts=v]", text: "Voltar para a anterior"
      assert_select "a[href='/configuracoes/backup'][aria-keyshortcuts=b]"
    end
    assert_no_broken_text

    post settings_backup_restore_path, params: { kept: kept.name }, headers: STREAM
    assert_response :unprocessable_entity
    assert_includes shown, "O Brain anterior, como estava em"
    @used = ticket_shown
    post settings_backup_restore_path, params: { kept: kept.name, gate: { ticket: @used } }, headers: STREAM
    perform_enqueued_jobs
    assert_equal [ "succeeded", "hoje" ], [ Backup::Restore.job.read["status"], brain.first ]
    get "#{PAGE}/relatorio"
    assert_select "[data-import-replaced]", 0
  end

  test "asks again when what is here, or in the folder, is not as he read it, and a second press or tab starts no other" do
    open_gate
    acting_as(:owner) { Task.open(title: "Ligar para o moinho", list: "mine") }
    confirm
    assert_response :unprocessable_entity
    assert_includes shown, "#{Task.count} tarefas"
    @brain2.join("vault/RAW/nova.md").write("nova")
    confirm
    assert_response :unprocessable_entity
    assert_includes shown, "5 documentos originais"
    assert_nil Backup::Restore.job.read

    open_gate
    other_tab = ticket_shown
    confirm
    assert_redirected_to "#{PAGE}/relatorio"
    id = Backup::Restore.job.read["id"]
    [ @used, other_tab ].each do |ticket|
      post PAGE, params: { brain2_folder: @brain2.to_s, gate: { ticket: } }, headers: STREAM
      assert_response :unprocessable_entity
      assert_includes response.body, "Uma restauração está em andamento"
    end
    assert_equal id, Backup::Restore.job.read["id"]
  end

  test "says beside the job why it stopped, with nothing changed, and on the page of an import again when this one came" do
    open_gate
    confirm
    @brain2.join("vault/RAW/nova.md").write("nova")
    perform_enqueued_jobs
    first_start
    get "#{PAGE}/relatorio"
    assert_select "[data-import-replaced=failed]", text: /nada mudou.*mudou desde que você a conferiu/m
    assert_select "[data-command=restore-back]", 0

    run = Run.create!(kind: Brain2::Import::KIND, status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "report" => {} })
    open_gate
    assert_match(/Este Brain já veio de uma importação, em \d\d\/\d\d\/\d{4}/, shown)
    assert run.persisted?
  end

  test "waits for what is under way, each in his words" do
    { "a backup" => [ -> { run_at_work Backup::KIND }, "copying" ], "Auto-sync" => [ -> { run_at_work AutoSync::KIND }, "syncing" ] }.each do |what, (begin_it, words)|
      run = begin_it.call
      post PAGE, params: { brain2_folder: @brain2.to_s }, headers: STREAM.merge("Accept" => "text/html")
      assert_select "[data-import-form] [data-import-refusal]", { text: I18n.t(words, scope: "imports.refusals") }, what
      run.destroy!
    end
  end

  test "a checkout refuses in plain words, on the page and at the press" do
    Backup::Restore.availability = -> { false }
    get PAGE
    assert_select "[data-import-refused=records]", text: /nunca mistura.*não foi instalado neste computador/
    assert_select "[data-command=brain2-import]", 0
    post PAGE, params: { brain2_folder: @brain2.to_s }, headers: STREAM.merge("Accept" => "text/html")
    assert_response :unprocessable_entity
    assert_select "[data-import-refusal]", text: /não foi instalado neste computador/
    assert_nil Backup::Restore.job.read
  end

  test "is no agent's, relaying him or not, and its folder's address is in no log, event or answer" do
    log = StringIO.new.tap { |io| Rails.logger.broadcast_to(@logger = ActiveSupport::Logger.new(io)) }
    open_gate
    confirm
    perform_enqueued_jobs
    first_start
    assert_equal "succeeded", Backup::Restore.job.read["status"]
    [ log.string.lines.grep_v(/Parameters|SELECT|INSERT|UPDATE/).join, Event.where("action LIKE 'restore%'").to_json, Health::Checks.restore.cause ].each { assert_not_includes it, @brain2.to_s }

    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }.token
    before = Backup::Restore.job.read["id"]
    reset!
    post PAGE, params: { brain2_folder: @brain2.to_s, quote: "pode importar" }, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }
    assert_includes [ 401, 403, 404, 406, 422 ], response.status
    assert_equal before, Backup::Restore.job.read["id"]
  ensure
    Rails.logger.stop_broadcasting_to(@logger)
  end

  private
    def open_gate
      post PAGE, params: { brain2_folder: @brain2.to_s }, headers: STREAM
      assert_response :unprocessable_entity
    end

    def confirm
      @used = ticket_shown
      post PAGE, params: { brain2_folder: @brain2.to_s, gate: { ticket: @used } }, headers: STREAM
    end

    def run_at_work(kind) = Run.create!(kind:, status: "na-fila", presence: "owner", actor_kind: "owner")
    def ticket_shown = Nokogiri::HTML(response.body).at_css("input[name='gate[ticket]']")["value"]
    def shown = gate_lines_shown.join("\n")
end

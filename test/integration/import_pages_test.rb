require "test_helper"
require_relative "../support/brain2_folder"
require_relative "../support/empty_brain"

# Importar do Brain 2 (P9-01b, O-04, C-07): the ways in, the folder, the gate that says what was found, and the report.
class ImportPagesTest < ActionDispatch::IntegrationTest
  include Brain2Folder, EmptyBrain, GateLines, DiskFixtures

  PAGE = "/configuracoes/instancia/importar"
  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1#{PAGE}" }.freeze

  setup do
    empty_the_brain
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    @folders = Pathname(Dir.mktmpdir("brain2-folder-"))
    @folder = write_bakery(@folders.join("padaria"))
    get dev_session_path
  end

  teardown { FileUtils.rm_rf(@folders) }

  test "asks for a folder and suggests none, and says what does not come before he types" do
    get PAGE

    assert_response :success
    assert_select "input[name=brain2_folder]" do |fields| assert_nil fields.sole["value"] end
    assert_select "[data-import-secrets]", text: /Chaves e senhas não vêm/
    assert_select "[data-import-form] li", text: "Processos · será ligada se houver dados dela"
    assert_no_broken_text
  end

  test "shows what was found before his yes, imports on it, and tells it in the report" do
    open_gate

    [ "Pasta: “padaria”.", "Versão do Brain 2: 2.63.4.", "9 eventos no histórico.", "1 objetivo no plano.", "4 documentos originais", "1 fonte configurada.", "serão ligadas, porque guardam dados seus: Processos",
      "Fica de fora 1 atalho", "Fica de fora 1 item oculto", "Não vêm: chaves e senhas", "o Brain só lê a pasta" ].each { assert_includes shown, it }
    assert_empty runs, "nothing before his yes"
    assert_not Brain::Extensions.on?("processes")

    confirm
    assert_redirected_to "#{PAGE}/relatorio"
    assert_equal [ "brain2.import", "run_launched" ], Approval.last.then { [ it.command, it.approvable.action ] }
    get "#{PAGE}/relatorio"
    assert_select "#run_#{runs.sole.id}", text: /Pode sair desta tela/

    runs.sole.execute_now
    get "#{PAGE}/relatorio"
    assert_select "[data-import-verdict=match]", text: /Tudo bate: 9 de 9 eventos.*2 avisos/m
    assert_select "#run_#{runs.sole.id}", 0
    assert_select "[data-import-part]", 6
    assert_select "[data-import-part=files]", text: /7 itens encontrados.*3 copiados.*1 igual a outro.*copia-da-ata\.md.*1 atalho.*atalho\.md/m
    assert_select "[data-import-part=records]", text: /Fontes com campos que este Brain não usa.*slack-socios/m
    assert_select "[data-import-part=goals] a[href='/planejamento/GOAL-1']"
    assert_select "details[open]", 0
    assert_not_includes response.body, @folders.to_s, "the report names the folder, never its address"
    assert_no_broken_text

    get PAGE
    assert_select "[data-import-done]"
    assert_select "[data-command=brain2-import]", 0
  end

  test "names in the gate and in the report what stays behind, and never says it matches" do
    @folder.join("vault/PLANNING/goals.md").open("a") { it.write("\n## Ideias\n### PROJ-9 — <b>Loja</b>\n- [ ] PROJ-9.1 Vitrine\n") }
    @folder.join("vault/PROCESSED/2026/11").mkpath
    @folder.join("vault/PROCESSED/2026/11/ata.md").write("segredo-demo do agente")
    @folder.join("vault/PROCESSED/_ledger/events.jsonl").open("a") { it.puts event(10, "action.opened", id: "TASK-0001", data: { "title" => "De novo", "owner" => "voce" }).to_json }
    @folder.join("config/watch.toml").open("a") { it.write("[[source]]\nkey = \"forno\"\nkind = \"termometro\"\n") }

    open_gate
    [ "Fica de fora 1 projeto escrito fora de um objetivo", "Fica de fora 1 entregável escrito fora de um projeto", "Fica de fora 1 texto que o agente escreveu", "Fica de fora 1 fonte de um tipo",
      "“PROJ-9 — <b>Loja</b>”", "“PROCESSED/2026/11/ata.md”", "“forno”",
      "O relatório dá o nome de cada coisa que fica de fora" ].each { assert_includes shown, it }

    confirm
    runs.sole.execute_now
    get "#{PAGE}/relatorio"
    assert_select "[data-import-verdict=match]", 0
    assert_select "[data-import-verdict=differs]", text: /Algo não bate.*existe só no Brain 2/m
    assert_select "[data-import-part=records][open] summary .badge", text: "diferente"
    assert_select "[data-import-part=records]", text: /PROJ-9 — <b>Loja<\/b>.*PROJ-9\.1 — Vitrine/m
    assert_select "[data-import-part=files]", text: /PROCESSED\/2026\/11\/ata\.md/
    assert_select "[data-import-part=files][open]", 0
    assert_select "[data-import-part=codes][open]", text: /TASK-0001/
    assert_not_includes response.body, "segredo-demo"
    assert_no_broken_text
  end

  test "names the first few of many in the gate, and says how many more the report has" do
    7.times { @folder.join("vault/ideia-#{it}.md").write("x") }

    open_gate
    assert_includes shown, "“ideia-0.md”, “ideia-1.md”, “ideia-2.md”, “ideia-3.md”, “ideia-4.md” e mais 2"
    assert_not_includes shown, "ideia-5.md"
  end

  test "asks again when the folder is not as he read it, and a ticket serves once" do
    open_gate
    ticket = ticket_shown
    @folder.join("vault/RAW/nova.md").write("nova")

    post PAGE, params: { brain2_folder: @folder.to_s, gate: { ticket: } }, headers: STREAM
    assert_response :unprocessable_entity
    assert_includes shown, "5 documentos originais"
    assert_empty runs

    confirm
    acting_as(:owner) { runs.sole.cancel }
    post PAGE, params: { brain2_folder: @folder.to_s, gate: { ticket: @used } }, headers: STREAM
    assert_response :unprocessable_entity
    assert_equal 1, runs.count
  end

  test "keeps what he typed when he cancels the gate, and says it nowhere else" do
    open_gate

    get PAGE
    assert_select "input[name=brain2_folder][value=?]", @folder.to_s
    assert_select "#toasts .alert", 0
    get PAGE
    assert_select "input[name=brain2_folder]" do |fields| assert_nil fields.sole["value"] end
    post PAGE, params: { brain2_folder: "/#{"é" * 1023}" }, headers: STREAM
    assert_response :unprocessable_entity
  end

  test "says beside the field what is wrong with the folder, keeping what he typed" do
    broken = write_bakery(@folders.join("estragada")).tap { it.join("vault/PLANNING/goals.md").binwrite("caf\xE9".b) }
    { "" => "Escreva o endereço", "padaria" => "endereço inteiro", @folders.to_s => "não parece ser a do Brain 2", broken.to_s => "não dá para ler o plano" }.each do |typed, words|
      post PAGE, params: { brain2_folder: typed }, headers: STREAM.merge("Accept" => "text/html")

      assert_response :unprocessable_entity
      assert_select "[data-import-refusal]", text: /#{words}/
      assert_select "input[name=brain2_folder]" do |fields| assert_equal typed, fields.sole["value"].to_s end
    end
  end

  test "refuses a Brain with records, on the page and at the press" do
    Area.create!(slug: "producao", name: "Produção")

    get PAGE
    assert_select "[data-import-refused=records]", text: /nunca mistura/
    assert_select "input[name=brain2_folder]", 0
    post PAGE, params: { brain2_folder: @folder.to_s }, headers: STREAM
    assert_response :unprocessable_entity
    assert_empty runs
  end

  test "tells one that stopped and one the computer cut, and leaves the way to begin again" do
    open_gate
    confirm
    just_before(Brain::Extensions::CoreImport, :finish) { raise RunKinds::Crash }
    assert_raises(RunKinds::Crash) { runs.sole.execute_now }

    get "#{PAGE}/relatorio"
    assert_select "#run_#{runs.sole.id}", text: /parou no meio da importação. Nada entrou/
    assert_select "[data-command=run-resume]"

    post run_resumption_path(runs.sole)
    @folder.join("vault/RAW/nova.md").write("nova")
    runs.sole.execute_now
    get "#{PAGE}/relatorio"
    assert_select "[data-step-message]", text: /mudou desde que você a conferiu.*Nada entrou neste Brain/
    get PAGE
    assert_select "input[name=brain2_folder][value=?]", @folder.to_s
  end

  test "is on Instância and among the ways to begin, and goes with its extension while what it brought stays" do
    get "/configuracoes/instancia"
    assert_select "[data-instance-import] a[href='#{PAGE}'][aria-keyshortcuts=i]"
    get "/configuracao/brain2"
    assert_select "[data-import-begin] a[href='#{PAGE}']"

    open_gate
    confirm
    runs.sole.execute_now
    acting_as(:owner) { Extension.find_by!(name: "brain2_import").turn_off }

    get "/configuracoes/instancia"
    assert_select "[data-instance-import]", 0
    get "/configuracao/inicio"
    assert_select "[data-beginning=brain2]", 1, "it is still a way to begin, which turns it on"
    [ PAGE, "#{PAGE}/relatorio" ].each do |path|
      get path
      assert_response :not_found
    end
    post PAGE, params: { brain2_folder: @folder.to_s }, headers: STREAM
    assert_response :not_found
    assert_equal 2, Task.count
  end

  test "is no part of the demo nor of the preview, whose Brain is there for show" do
    %i[ demo preview ].each do |show|
      Rails.configuration.x.public_send("#{show}=", true)
      [ PAGE, "#{PAGE}/relatorio" ].each do |path|
        get path
        assert_response :not_found, show.to_s
      end
      get "/configuracoes/instancia"
      assert_select "[data-instance-import]", 0
      assert_empty Setup.new.beginnings
    ensure
      Rails.configuration.x.public_send("#{show}=", false)
    end
  end

  test "is no agent's: neither a token nor another format opens it, and the log keeps no address" do
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }.token
    reset!
    [ [ :get, PAGE ], [ :get, "#{PAGE}/relatorio" ], [ :post, PAGE ] ].each do |verb, path|
      public_send(verb, path, params: { brain2_folder: @folder.to_s, quote: "pode importar" }, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" })
      assert_includes [ 401, 403, 404, 406, 422 ], response.status, path
    end
    assert_empty runs
  end

  test "writes neither the folder's address nor its name in the log, refused, opened or imported" do
    log = logging do
      post PAGE, params: { brain2_folder: @folders.to_s }, headers: STREAM
      assert_response :unprocessable_entity
      open_gate
      confirm
      just_before(Brain::Extensions::CoreImport, :finish) { raise Errno::EIO, @folder.to_s }
      runs.sole.execute_now
    end

    assert_equal "falhou", runs.sole.status
    assert_match(/import run \d+: Errno::EIO/, log)
    [ @folders.to_s, @folders.basename.to_s, "padaria" ].each { assert_not_includes log, it }
    assert_equal "[FILTERED]", ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter("brain2_folder" => @folder.to_s)["brain2_folder"]
  end

  private
    # What an installed Brain logs while the block runs, whose level is info.
    def logging
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io).tap { it.level = :info }
      loggers = [ ActionController::Base, ActiveRecord::Base ].to_h { [ it, it.logger ] }
      loggers.each_key { it.logger = logger }
      Rails.logger.broadcast_to(logger)
      yield
      io.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
      loggers&.each { |owner, original| owner.logger = original }
    end

    def open_gate
      post PAGE, params: { brain2_folder: @folder.to_s }, headers: STREAM
      assert_response :unprocessable_entity
    end

    def confirm
      @used = ticket_shown
      post PAGE, params: { brain2_folder: @folder.to_s, gate: { ticket: @used } }, headers: STREAM
    end

    def ticket_shown = Nokogiri::HTML(response.body).at_css("input[name='gate[ticket]']")["value"]
    def shown = gate_lines_shown.join("\n")
    def runs = Run.where(kind: Brain2::Import::KIND)
end

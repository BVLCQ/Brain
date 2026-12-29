require "test_helper"

# Portas (P6-08; the owner's pick D of `cfg-portas`, Q-50): each door with whose it is, where its sends go, whether the agent has its tools and
# how each send is approved; and Exportações, with the only editor of the default folder.
class PortasTest < ActionDispatch::IntegrationTest
  include DiskFixtures, GoalFolderFixtures, McpCalls

  FOLDER = "/configuracoes/portas/exportacoes/pasta"
  PAGE = "/configuracoes/portas?porta=exports"

  setup { get dev_session_path }

  test "says of each door where it goes, by which agent, of which extension, and whether that agent has the tools" do
    on "google", "focus", "opportunity_drive"

    { "calendar" => [ "Google Agenda", "Google" ], "docs" => [ "Google Docs e Google Drive", "Google" ], "focus" => [ "Google Agenda", "Foco" ],
      "opportunity_drive" => [ "Google Drive e Google Docs", nil ] }.each do |door, (services, extension)|
      get settings_doors_path(porta: door)
      assert_select "[data-door-detail=#{door}] [data-door-route]", { text: "#{services}, pelo conector do agente Claude Code" }, door
      assert_select "[data-door-connection=unprobed] a[href=?]", settings_connections_path
      assert_select "[data-door-extension]", text: /\A\s*#{extension}/
      assert_no_match(/translation.missing/i, response.body, door)
    end
    assert_select "[data-door-extension] a[href]", { count: 1 }, "Pastas de oportunidade has a page, where each is undone"

    probed "docs"
    get settings_doors_path(porta: "docs")
    assert_select "[data-door-connection=available]"
    get settings_doors_path(porta: "calendar")
    assert_select "[data-door-connection=unavailable]"
  end

  test "counts the doors that take data out, and says there are others of extensions that are off" do
    get settings_doors_path
    assert_select "[data-doors-foot]", text: /Nenhuma porta ligada leva dados para fora pelo seu agente/
    assert_select "[data-doors-hidden]", text: /\A#{DoorSetting.declared.size} portas de extensões desligadas não aparecem/

    on "google"
    acting_as(:owner) { [ DoorSetting.new(door: "docs"), DoorSetting.new(door: "backup") ].each(&:turn_on) }
    get settings_doors_path
    assert_select "[data-doors-foot]", text: /1 porta ligada leva dados para fora pelo seu agente/
  end

  test "shows Exportações with no switch to turn on, and only the way to turn off one left on" do
    get PAGE
    assert_select "[data-door=exports] a", text: /Exportações.*neste computador/m
    assert_select "[data-door-detail=exports]" do
      assert_select "p", text: /Não é uma porta: não precisa ligar nem aprovar/
      assert_select "[data-export-folder]", text: "a pasta de exportações do Brain, junto dos seus dados"
      assert_select "input[name='exports[export_folder]']:not([value])"
      assert_select "[data-command=door-on], [data-command=door-off], [data-command=export-folder-own], [data-exports-switch]", count: 0
      assert_select "[data-exports-drive] a[href=?]", settings_extensions_path
    end

    on "google"
    acting_as(:owner) { DoorSetting.new(door: "exports").turn_on }
    get PAGE
    assert_select "[data-exports-switch]", text: /não muda nada/
    assert_select "[data-command=door-on]", count: 0
    assert_select "button[data-command=door-off][aria-keyshortcuts=d]"
    assert_select "[data-exports-drive] a[href=?]", settings_doors_path(porta: "docs")
  end

  test "takes his folder with an undo, exports there, says it by its name alone, and gives it back" do
    patch FOLDER, params: { exports: { export_folder: " #{his("Contadora <b>")} " } }
    assert_redirected_to PAGE
    assert_equal [ Event.find_by!(action: "preference_export_folder_changed").id ], flash[:undo]
    assert_equal "As próximas exportações vão para a pasta “Contadora <b>”. O que já foi exportado fica onde está.", flash[:notice]
    follow_redirect!
    assert_select "[data-export-folder]", text: "“Contadora <b>”"
    assert_no_match chosen_folder.to_s, response.body
    export
    assert_equal %w[ brain-goal-91.html brain-goal-91.md ], his("Contadora <b>").children.reject { it.basename.to_s.start_with?(".") }.map { it.basename.to_s }.grep(/brain/).sort

    assert_select "button[data-command=export-folder-own][aria-keyshortcuts=b]"
    patch FOLDER, params: { exports: { export_folder: "" } }
    assert_nil Export::Defaults.current.folder
    follow_redirect!
    assert_select "[data-export-folder]", text: /do Brain/
  end

  test "says beside the field why a folder was refused, keeps what he typed there, and leaves the log without it" do
    code = Pathname(File.realpath(clone_folder("forno-site-demo")))
    data = Health::Checks.machine.data_dir.join("originais").tap(&:mkpath)
    shortcut = chosen_folder.join("atalho").tap { it.make_symlink(his("Alvo")) }
    { "#{chosen_folder}/nada\"><b>" => /não está neste computador agora/, "/usr" => /é do sistema/, data.to_s => /é do próprio Brain/,
      code.to_s => /repositório de código/, "notas" => /endereço inteiro/ }.each do |typed, why|
      log = logged { patch FOLDER, params: { exports: { export_folder: typed } } }
      assert_response :unprocessable_entity, typed
      field = css_select("form[data-live-until-asked] input[aria-invalid=true]").sole
      assert_equal typed, field["value"]
      assert_select "##{field["aria-describedby"].split.last}[role=alert]", text: why
      assert_no_match typed, log unless typed.in?(%w[ /usr notas ])
    end
    patch FOLDER, params: { exports: { export_folder: shortcut.to_s } }
    assert_equal his("Alvo").to_s, Export::Defaults.current.folder, "a shortcut is kept as the folder it leads to"
  end

  test "names the service of a folder that a cloud keeps" do
    patch FOLDER, params: { exports: { export_folder: his("Google Drive").to_s } }
    follow_redirect!
    assert_select "[data-export-synced]", text: /Google Drive/
  end

  # ADR-0025 item 12, in the list too: green and "neste computador" are Brain's own folder's alone.
  test "says in the list and beside the folder what it knows of where the exports go" do
    state = -> { get(PAGE) && css_select("[data-door=exports] a").sole.then { [ it.text.squish, it.css(".status-success").size ] } }
    assert_equal [ "Exportações neste computador", 1 ], state.call

    { his("Google Drive").to_s => "Exportações sai pelo Google Drive", File.join(Dir.home, "Documents") => "Exportações não dá para saber", "/Volumes/nas" => "Exportações não dá para saber" }.each do |folder, said|
      Preference.current.tap { it.export_defaults = { "exports" => { "folder" => folder } } }.save!
      assert_equal [ said, 0 ], state.call, folder
      assert_select "[data-export-unknown]", { count: said.end_with?("saber") ? 1 : 0, text: /não sabe se algo copia os arquivos para fora/ }, folder
    end

    acting_as(:owner) { DoorSetting.new(door: "exports").turn_on }
    assert_equal [ "Exportações não dá para saber", 0 ], state.call, "the switch of before says nothing of the folder"

    Preference.current.tap { it.export_defaults = {} }.save!
    Health::Checks.machine.data_dir_usual = false
    assert_equal [ "Exportações não dá para saber", 0 ], state.call
  end

  test "says that a paste too long is refused, and never cuts it" do
    get PAGE
    assert_select "#exports_folder_path:not([maxlength])"
    patch FOLDER, params: { exports: { export_folder: "/#{"a" * LocalFolder::MAX_LENGTH}" } }
    assert_response :unprocessable_entity
    assert_select "#exports-folder-refused", text: /longo demais/
  end

  test "lets no agent name the folder, by any voice" do
    %i[ relay write unattended ].each do |kind|
      patch FOLDER, params: { exports: { export_folder: his.to_s }, quote: "põe nessa pasta" }.to_json, headers: mcp_headers(mcp_token(kind)).merge("Accept" => "application/json")
      assert_includes [ 401, 403, 404, 406 ], response.status, kind.to_s
    end
    assert_nil Export::Defaults.current.folder
  end

  private
    def on(*extensions) = extensions.each { |name| Extension.find_or_initialize_by(name:).update!(version: "1.0.0", kind: "official", enabled: true) }

    # The last probe, by the agent the doors use, that found this door's tools and no other's.
    def probed(door)
      Run.create!(kind: "connection_probe", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "connection" => "google", "harness" => Doors::AgentRun.agent.id })
      Connections::Probe.create!(connection: "google", status: "ok", tools: DoorSetting.new(door:).tools.map { { "name" => it, "inputs" => [] } })
    end

    def logged
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io).tap { it.level = :debug }
      Rails.logger.broadcast_to(logger)
      yield
      io.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
    end
end

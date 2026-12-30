require "test_helper"

# Exportar on a goal's page (P6-04, C-09; the owner's pick b of `goal`): its folder, its export and its Desfazer.
class GoalExportTest < ActionDispatch::IntegrationTest
  include DiskFixtures, GoalFolderFixtures, McpCalls

  PAGE = "/planejamento/GOAL-91?aba=exportar"
  FOLDER = "/planejamento/GOAL-91/pasta-de-exportacao"

  setup { get dev_session_path }

  test "draws the tab with the general folder, the names it writes, and nothing exported" do
    get PAGE

    assert_select "[data-goal-export]" do
      assert_select "p", text: /Escreve brain-goal-91\.md e brain-goal-91\.html/
      assert_select "[data-export-folder]", text: "a pasta geral das exportações"
      assert_select "input[name='goal[export_folder]']:not([value])"
      assert_select "[data-command=goal-export-general]", count: 0
      assert_select "form[action='/exportacoes'] input[name='export[subject]'][value=GOAL-91]"
      assert_select "button[data-command=export][aria-keyshortcuts=r]", text: "Exportar agora"
      assert_select "[data-destination=local]", count: 0
      assert_select "[data-export-last]", count: 0
    end
  end

  test "takes his folder with an undo, exports there, and shows it by its name alone" do
    patch FOLDER, params: { goal: { export_folder: " #{his("Contadora <b>")} " } }
    assert_redirected_to PAGE
    assert_equal [ goal.events.find_by!(action: "goal_export_folder_changed").id ], flash[:undo]
    follow_redirect!
    assert_select "[data-export-folder]", text: "“Contadora <b>”"
    assert_select "p", text: /Escreve brain-goal\.md e brain-goal\.html/
    assert_no_match chosen_folder.to_s, response.body

    post exports_path, params: { export: { kind: "goal", subject: "GOAL-91", local: "true", drive: "" } }, headers: { "Referer" => "http://127.0.0.1#{PAGE}" }
    assert_redirected_to "http://127.0.0.1#{PAGE}"
    assert_equal %w[ brain-goal.html brain-goal.md ], names(his("Contadora <b>"))
    get PAGE
    assert_select "[data-export-last]", text: /brain-goal\.md e brain-goal\.html · .* · pasta de exportação/
    assert_select "[data-export-last] form[action=?] button[aria-keyshortcuts=u]", event_undo_path(exported(Export.last))

    patch FOLDER, params: { goal: { export_folder: "" } }
    get PAGE
    assert_select "[data-export-last]", text: /brain-goal\.md e brain-goal\.html · .* · na pasta de antes/
    assert_nil goal.reload.export_folder
  end

  test "says beside the field why a folder was refused, with what he typed" do
    typed = "#{chosen_folder}/nada\"><b>"
    patch FOLDER, params: { goal: { export_folder: typed } }

    assert_response :unprocessable_entity
    assert_select "[data-goal-tab=exportar]"
    field = css_select("form[data-live-until-asked] input[aria-invalid=true]").sole
    assert_equal typed, field["value"]
    assert_select "##{field["aria-describedby"].split.last}[role=alert]", text: /não está neste computador agora/
    assert_nil goal.reload.export_folder
  end

  test "refuses a paste too long, whole, and never cuts it" do
    get PAGE
    assert_select "#goal_export_folder_path:not([maxlength])"
    patch FOLDER, params: { goal: { export_folder: "/#{"a" * LocalFolder::MAX_LENGTH}" } }
    assert_response :unprocessable_entity
    assert_select "#goal-export-folder-refused", text: /longo demais/
  end

  test "names the service of a folder that a cloud keeps" do
    goal.update_columns(export_folder: his("Google Drive").to_s)
    get PAGE
    assert_select "[data-export-synced]", text: /Google Drive/
  end

  test "says that nobody can tell where a folder's files go, his or the general one, and nothing of Brain's own" do
    get PAGE
    assert_select "[data-export-synced], [data-export-unknown]", 0

    goal.update_columns(export_folder: File.join(Dir.home, "Documents"))
    get PAGE
    assert_select "[data-export-unknown]", text: /não sabe se algo copia os arquivos para fora/

    goal.update_columns(export_folder: nil)
    Preference.current.tap { it.export_defaults = { "exports" => { "folder" => "/Volumes/nas" } } }.save!
    get PAGE
    assert_select "[data-export-unknown]", 1
  end

  test "lets no agent name a folder of the computer or a new one of Drive, by any door" do
    %i[ relay write unattended ].each do |kind|
      patch FOLDER, params: { goal: { export_folder: his.to_s }, quote: "põe nessa pasta" }.to_json, headers: mcp_headers(mcp_token(kind)).merge("Accept" => "application/json")
      assert_includes [ 401, 403, 404, 406 ], response.status, kind.to_s
    end
    assert_nil goal.reload.export_folder

    open_the_drive
    body, failed = mcp_call "brain_doors", { action: "export", params: { kind: "goal", subject: GOAL, drive: FakeDocs::LINK }, quote: "manda pro drive" }, token: mcp_token(:relay)
    assert failed
    assert_match "só o dono dá", body.dig("error", "message")
    assert_empty Export.all
  end
end

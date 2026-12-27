require "test_helper"

# Exportar on the map's page (P6-03e, the owner's pick a of `mapa`): the panel, its export and its Desfazer, on the page's face.
class MapExportTest < ActionDispatch::IntegrationTest
  include DiskFixtures, MapExportFixtures, McpCalls

  PAGE = "/portfolio?aba=mapa"

  setup do
    turn_on_the_portfolio
    get dev_session_path
  end

  test "draws the panel with Drive closed: the folder fixed, the switch off and no link sent" do
    get PAGE

    assert_select "[data-export-panel=?]", kind, count: 1 do
      assert_select "form[action='/exportacoes'] input[type=hidden][name='export[kind]'][value=?]", kind
      assert_select "[data-destination=local][checked][disabled]"
      assert_select "[data-destination=drive][disabled]:not([checked])"
      assert_select "fieldset[hidden][disabled] input[name='export[drive]'][required]"
      assert_select "[data-drive-closed] a[href='/configuracoes/portas?porta=docs']"
      assert_select "button[type=submit][aria-keyshortcuts=e]", text: "Exportar mapa"
      assert_select "[data-export-last]", count: 0
    end
    assert_select "main", text: /#{Regexp.escape(folder.to_s)}/, count: 0
  end

  test "exports from the page, says so with Desfazer, and shows the last one with its own" do
    get PAGE
    post exports_path, params: { export: { kind:, local: "true", drive: "" } }, headers: { "Referer" => "http://127.0.0.1#{PAGE}" }
    export = Export.sole

    assert_redirected_to "http://127.0.0.1#{PAGE}"
    assert_equal "#{export.code}: Mapa de oportunidades na pasta de exportação, em Markdown e em página HTML.", flash[:notice]
    assert_equal [ exported(export).id ], flash[:undo]
    get PAGE
    assert_select "[data-export-last]", text: /Último: brain-map\.md e brain-map\.html ·\s+#{export.exported_on.strftime("%d\\/%m\\/%Y")} · pasta de exportação\s+#{export.code}/
    assert_select "[data-export-last] form[action=?] button[aria-keyshortcuts=u]", event_undo_path(exported(export))

    undo(exported(export))
    get PAGE
    assert_select "[data-export-last]", count: 0
    undo(export.events.find_by!(action: "export_undone"))
    get PAGE
    assert_select "[data-export-last] form[action=?]", event_undo_path(export.events.find_by!(action: "export_redone"))
  end

  test "asks for Drive with the folder's link, remembers it, and sends nothing before his yes" do
    open_the_drive
    get PAGE
    assert_select "[data-destination=drive]:not([disabled]):not([checked])"

    post exports_path, params: { export: { kind:, local: "true", drive: FakeDocs::LINK } }, headers: { "Referer" => "http://127.0.0.1#{PAGE}" }
    assert_match "espera o seu sim em Revisão", flash[:notice]
    assert_equal [ 0, "waiting" ], [ runs_of_the_agent, fresh(Export.sole).standing ]
    get PAGE
    assert_select "[data-destination=drive][checked]"
    assert_select "fieldset:not([hidden]) input[type=url][value=?]", "https://drive.google.com/drive/folders/#{FakeDocs::FOLDER_ID}"
    assert_select "[data-export-last]", text: /pasta de exportação e Google Drive, esperando o seu sim/

    get export_path(Export.sole)
    assert_select "article h2", text: "Enviar ao Drive: “Mapa de oportunidades”"
    assert_select "[data-document] li", text: "# Mapa de oportunidades"
    send_it(Export.sole)
    get PAGE
    assert_select "[data-export-last]", text: /pasta de exportação e Google Drive\s/
  end

  test "says everywhere that one character more than the agent can take is held, and that one less waits for his yes" do
    open_the_drive
    area = areas(:financeiro)
    room = room_for(export_map(drive: FakeDocs::LINK))
    held = "longo demais"

    { room => [ "waiting", "espera", false ], room + 1 => [ "held", "impedido", true ] }.each do |more, (standing, word, refused)|
      area.update_columns(name: "Financeiro#{"é" * more}")
      post exports_path, params: { export: { kind:, local: "true", drive: FakeDocs::LINK } }, headers: { "Referer" => "http://127.0.0.1#{PAGE}" }
      export = Export.last
      assert_equal [ standing, refused ], [ fresh(export).standing, fresh(export).trouble.present? ]
      told = [ flash[:notice] ]
      get PAGE
      told << css_select("[data-export-last]").text
      get export_path(export)
      told << css_select("[data-standing]").text
      get export_path(export, format: :json)
      told << response.parsed_body["summary"]
      told << mcp_call("brain_doors", { action: "export_show", params: { id: export.code } }, token: mcp_token(:read)).first["summary"]
      post exports_path(format: :json), params: { export: { kind: } }, as: :json
      told << response.parsed_body["summary"]
      made = [ response.parsed_body.dig("data", "drive") ]
      body = mcp_call("brain_doors", { action: "export", params: { kind: }, quote: "exporta o mapa" }, token: mcp_token(:relay)).first
      told << body["summary"]
      made << body.dig("data", "drive")

      assert_equal [ word, word ], made
      told.each { |words| assert_equal [ refused, !refused ], [ words.include?(held), words.match?(/esper(?:a|ando) o seu sim/i) ], words }
    end
  end

  test "keeps the folder of an export that did not go to Drive, by the switch or by a closed door" do
    open_the_drive
    link = "https://drive.google.com/drive/folders/#{FakeDocs::FOLDER_ID}"
    export_map(drive: FakeDocs::LINK)
    export_map(drive: "")
    assert_not export_map.drive.asked?, "as last time: not to Drive"
    get PAGE
    assert_select "[data-destination=drive]:not([checked])"
    assert_select "fieldset[hidden] input[type=url][value=?]", link

    export_map(drive: FakeDocs::LINK)
    acting_as(:owner) { Extension.find_by!(name: "google").turn_off }
    post exports_path, params: { export: { kind:, local: "true", drive: "" } }, headers: { "Referer" => "http://127.0.0.1#{PAGE}" }
    acting_as(:owner) { Extension.turn_on("google") }
    get PAGE
    assert_select "input[type=url][value=?]", link
    assert_predicate Preference.current, :valid?
  end

  test "says in a toast why an export was refused, and writes nothing" do
    post exports_path, params: { export: { kind:, local: "true", drive: "https://example.com/pasta" } }, headers: { "Referer" => "http://127.0.0.1#{PAGE}" }

    assert_redirected_to "http://127.0.0.1#{PAGE}"
    assert_match "Isso não é o link de uma pasta do Google Drive", flash[:alert]
    assert_empty Export.all
  end

  test "keeps a refused link in its field with the reason, until the page is asked for again" do
    open_the_drive
    typed = "https://drive.google.com/file/d/1Mapa_demo/\"><b>"
    post exports_path, params: { export: { kind:, local: "true", drive: typed } }, headers: { "Referer" => "http://127.0.0.1#{PAGE}" }
    follow_redirect!

    assert_select "[data-destination=drive][checked]"
    field = css_select("fieldset:not([hidden]) input[type=url][aria-invalid=true]").sole
    assert_equal typed, field["value"]
    assert_select "##{field["aria-describedby"].split.last}[role=alert]", text: /Isso não é o link de uma pasta/
    assert_match "Isso não é o link de uma pasta", css_select("#toasts .alert").sole.text, "the reason is the only toast, and not the link he typed"
    get PAGE
    assert_select "input[type=url][aria-invalid]", count: 0
  end

  test "has no panel on an empty map, and neither page nor kind while the extension is off" do
    export = export_map
    Opportunities::Opportunity.delete_all
    get PAGE
    assert_select "[data-portfolio-empty]"
    assert_select "[data-export-panel]", count: 0

    acting_as(:owner) { extensions(:opportunities).turn_off }
    assert_nil Export::Panel.for(Opportunities::MapExport)
    get PAGE
    assert_response :not_found
    post exports_path(format: :json), params: { export: { kind: } }, as: :json
    assert_match "desligada", response.parsed_body.dig("error", "message")
    get export_path(export)
    assert_select "dd", text: "Mapa de oportunidades"
    assert_select "[data-changed]", count: 0
  end

  private
    # How many characters more the agent could still be handed of this export.
    def room_for(export)
      payload = fresh(export).payload
      (0..Harness::Restriction::PROMPT_MAX).bsearch { |more| !Doors::AgentRun.fits?(payload.merge("content" => payload["content"] + "é" * more)) } - 1
    end
end

require "test_helper"

# `doors.export` (P6-03 part c) as the owner's session, the CLI and MCP call it: his act, in the folder he chose, which it
# never names.
class ExportsTest < ActionDispatch::IntegrationTest
  include FakeDocs, McpCalls

  setup :let_agents_bring_all

  test "exports for the owner in JSON, replaces, and is undone by the command" do
    get dev_session_path
    first, second = 2.times.map do |turn|
      goals(:sem_sustos).update_columns(title: "Título #{turn}")
      post exports_path, params: { kind: "goal", subject: "goal-91", local: true }, as: :json
      assert_response :created
      response.parsed_body
    end

    assert_equal({ "code" => "PUB-0001", "kind" => "goal", "subject" => GOAL, "status" => "feito", "drive" => "nao", "replaced" => nil, "folder" => folder.to_s }, first["data"].except("files"))
    assert_equal %w[ brain-goal-91.md brain-goal-91.html ], first["data"]["files"].values.pluck("name")
    assert_equal [ "PUB-0002", "PUB-0001" ], second["data"].values_at("code", "replaced")
    assert_equal Digest::SHA256.file(place).hexdigest, second.dig("data", "files", "md", "sha256")
    assert_match "no lugar de PUB-0001", second["summary"]
    assert_no_match folder.to_s, second["summary"]

    post event_undo_path(exported(Export.last)), as: :json
    assert_response :success
    assert_match "# Título 0", place.read
    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "body", text: /exportou GOAL-91/
  end

  test "takes an agent's call with his words, sends one without them to the gate, and refuses an unattended run" do
    params = { kind: "goal", subject: GOAL }
    { relay: 201, write: 403, read: 403, unattended: 403 }.each do |kind, status|
      post exports_path, params: params.merge(quote: "pode exportar").compact.to_json, headers: mcp_headers(mcp_token(kind)).merge("Accept" => "application/json")
      assert_response status, "#{kind}: #{response.body}"
    end
    assert_equal [ "PUB-0001" ], Export.pluck(:code)
    assert_equal "pode exportar", Event.find_by!(action: "export_exported").quote

    body, failed = mcp_call "brain_doors", { action: "export", params: { kind: "bolo" }, quote: "pode exportar" }, token: mcp_token(:relay)
    assert failed
    assert_equal "Tipo de exportação desconhecido: bolo. Os que há agora: goal. Nada foi gravado.", body.dig("error", "message")
  end

  test "words the refusal of an undo in the toast, with no command and no folder in it" do
    get dev_session_path
    export("Um")
    place.write("minha versão")
    post event_undo_path(exported(Export.last))

    assert_equal I18n.t("exports.refusals.not_ours", name: "brain-goal-91.md"), flash[:alert]
    assert_equal "minha versão", place.read
  end

  test "takes a relay from what waits to his yes and the link, and an agent alone or unattended nowhere" do
    open_the_drive
    to_drive("Um")
    asked, failed = mcp_call "brain_doors", { action: "export", params: { kind: "goal", subject: GOAL, drive: FakeDocs::LINK }, quote: "exporta e manda pro drive" }, token: mcp_token(:relay)
    assert_not failed, asked.inspect
    assert_equal "espera", asked.dig("data", "drive")
    export = Export.last

    shown = read_export(export)
    assert_equal text_of(export).lines(chomp: true), JSON.parse(shown["payload"])["content"].then { it.last.empty? ? it[..-2] : it }
    assert_equal true, shown["waiting"]
    call = { action: "export_send", params: { export_id: export.code, digest: shown["digest"], prov: "declarado", source: export.code } }
    %i[ write unattended ].each { |kind| assert mcp_call("brain_doors", call, token: mcp_token(kind)).last, kind.to_s }
    assert mcp_call("brain_doors", call.deep_merge(params: { digest: nil }, quote: "ok").tap { it[:params].compact! }, token: mcp_token(:relay)).last
    assert_equal 0, Run.where(kind: "export_send").count

    sent, failed = mcp_call "brain_doors", call.merge(quote: "ok"), token: mcp_token(:relay)
    assert_not failed, sent.inspect
    Run.find(sent.dig("data", "run")).execute_now
    assert_equal [ true, "https://docs.google.com/document/d/#{docs.keys.sole}/edit", nil ], read_export(export).values_at("there", "document", "digest")
  end

  # The three places he reads it in are one form (#402), and drawing it changes nothing of what he approves.
  test "shows the document as a document in Revisão, on its page and in the dialog, whole and escaped" do
    open_the_drive
    get dev_session_path
    export = to_drive("Forno <b>novo</b> | #{"a" * 300}")
    acting_as(:owner) { goals(:sem_sustos).update_columns(why: "Uma razão\n\nOutra") }
    lines = text_of(export).split("\n", -1)
    drive = fresh(export)
    ticket = Gate.new(Exports::SendingsController.command_declarations.fetch("create"), payload: drive.shown, destination: drive.destination)

    shown = { reviews_path(tipo: "exportacoes", item: export.code) => "[data-payload]", export_path(export) => "[data-payload]" }.map do |path, box|
      get path
      assert_select "h2, h3", text: "Enviar ao Drive: Objetivo #{GOAL}"
      read_document(box)
    end
    post export_sending_path(export), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    assert_response :unprocessable_entity
    assert_select "[data-gate-digest]", text: ticket.short_digest
    dialog = read_document("[data-gate-payload]")

    assert_equal [ lines ], shown.map(&:first).uniq
    assert_equal lines, dialog.first
    assert_includes lines, ""
    assert_match(/um documento novo na pasta #{FakeDocs::FOLDER_ID}/, dialog.second)
    assert_equal [ dialog ], shown.uniq
    assert_equal drive.payload.except("content").size, dialog.last.size
    assert_includes dialog.last, [ "Nome do documento", "brain-goal-91" ]
    assert_no_match(/<b>novo/, response.body)
    assert_equal drive.shown, JSON.parse(read_export(export)["payload"])
  end

  test "says on the page why nothing can leave, offers Não enviar alone, and has no page for an unknown code" do
    open_the_drive
    get dev_session_path
    export = to_drive("Um")
    acting_as(:owner) { Extension.find_by!(name: "google").turn_off }

    [ export_path(export), reviews_path(tipo: "exportacoes", item: export.code) ].each do |path|
      get path
      assert_response :success
      assert_select "[data-note]", text: /ligue a extensão Google/
      assert_select "[data-command=export-send]", count: 0
      assert_select "[data-command=export-drop]", count: 1
      assert_select "main", text: /#{Regexp.escape(folder.to_s)}/, count: 0
    end
    post export_sending_path(export)
    assert_match "ligue a extensão Google", flash[:alert].to_s + response.body
    get "/exportacoes/PUB-0099"
    assert_response :not_found
  end

  private
    # The lines, where it goes, and the rest that is handed over, but for the digest, which is the dialog's.
    def read_document(box)
      assert_select "[data-document]", count: 1
      [ css_select("[data-document] #{box} li").map(&:text), css_select("[data-document-destination]").text,
        css_select("[data-document-fields] dt").map(&:text).zip(css_select("[data-document-fields] dd").map { it.text.strip }).reject { it.first == "impressão digital do conteúdo" } ]
    end

    def read_export(export) = mcp_call("brain_doors", { action: "export_show", params: { id: export.code } }, token: mcp_token(:read)).first.dig("data", "drive")
end

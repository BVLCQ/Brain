require "test_helper"

# `doors.export` (P6-03 part c) as the owner's session, the CLI and MCP call it: his act, in the folder he chose, which it
# never names.
class ExportsTest < ActionDispatch::IntegrationTest
  include ExportFixtures, McpCalls

  test "exports for the owner in JSON, replaces, and is undone by the command" do
    get dev_session_path
    first, second = 2.times.map do |turn|
      goals(:sem_sustos).update_columns(title: "Título #{turn}")
      post exports_path, params: { kind: "goal", subject: "goal-91", local: true }, as: :json
      assert_response :created
      response.parsed_body
    end

    assert_equal({ "code" => "PUB-0001", "kind" => "goal", "subject" => GOAL, "status" => "feito", "replaced" => nil, "folder" => folder.to_s }, first["data"].except("files"))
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
    assert_equal "Tipo de exportação desconhecido: bolo. Nada foi gravado.", body.dig("error", "message")
  end

  test "words the refusal of an undo in the toast, with no command and no folder in it" do
    get dev_session_path
    export("Um")
    place.write("minha versão")
    post event_undo_path(exported(Export.last))

    assert_equal I18n.t("exports.refusals.not_ours", name: "brain-goal-91.md"), flash[:alert]
    assert_equal "minha versão", place.read
  end
end

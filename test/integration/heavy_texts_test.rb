require "test_helper"

# The longest text a command declares goes in by each door, however it is written (spec/01 §8): the limit is of characters, and a body is bytes.
class HeavyTextsTest < ActionDispatch::IntegrationTest
  include McpCalls

  LIMIT = Documents::SnapshotsController::CONTENT_LIMIT
  # An ordinary letter, two bytes, and an emoji as a program that writes only ASCII sends it: 12 bytes, 60 MB in all.
  WRITTEN = { "a" => "a", "ç" => "ç", "\u{1F35E}" => '\\ud83c\\udf5e' }.freeze

  setup { @token = mcp_token(:write) }

  WRITTEN.each do |character, written|
    test "keeps a snapshot of #{LIMIT} characters, #{written} each, sent to the command and to /mcp" do
      post documents_snapshots_path(format: :json), params: %({"source_key":"slack-forno","content":"#{written * LIMIT}"}), headers: mcp_headers(@token)
      assert_response :created
      assert kept("slack-forno") == character * LIMIT

      call = { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "brain_inbox", arguments: { action: "snapshot_save", params: { source_key: "slack-padaria", content: "MASSA" } } } }
      post "/mcp", params: call.to_json.sub("MASSA") { "b" + written * (LIMIT - 1) }, headers: mcp_headers(@token)
      assert_response :success
      assert_not response.parsed_body.dig("result", "isError"), response.body.first(500)
      assert kept("slack-padaria") == "b" + character * (LIMIT - 1)
    end
  end

  test "keeps an original's text as long, in words of its own past that" do
    recording = acting_as(:owner) { Original.capture(io: StringIO.new("áudio"), filename: "reuniao-gravada.m4a") }
    post document_artifact_path(recording, format: :json), params: { kind: "reuniao", title: "Reunião gravada", text: "ç" * LIMIT, prov: "doc" }.to_json, headers: mcp_headers(@token)
    assert_response :created
    assert_equal LIMIT, recording.reload.extracted_text.length

    post documents_snapshots_path(format: :json), params: { source_key: "slack-forno", content: "ç" * (LIMIT + 1) }.to_json, headers: mcp_headers(@token)
    assert_response :bad_request
    assert_equal I18n.t("brain.errors.param_too_long", field: "content", max: LIMIT), response.parsed_body.dig("error", "message")
  end

  private
    def kept(key) = Original.find_by!(key:).file.download.force_encoding(Encoding::UTF_8).chomp
end

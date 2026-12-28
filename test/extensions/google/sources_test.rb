require "test_helper"

# The kinds of source `google` reads (P4-13b, G-03, spec/07 §7), registered through the public API only. Brain never calls
# Google (ADR-0007): what an agent reads them with are its own connector's tools, by the names P0-07 proved for Claude Code.
class Google::SourcesTest < ActiveSupport::TestCase
  test "registers gmail, gcal, drive and drive-doc, each with its words, its signal and how it is read" do
    kinds = Source::Kind.all.select { it.extension == "google" }.index_by(&:key)

    assert_equal %w[ drive drive-doc gcal gmail ], kinds.keys.sort
    assert_equal [ [ "Gmail", nil, false, false ], [ "Agenda", "meeting_happened", false, false ], [ "Drive", nil, false, true ],
      [ "Documento do Drive", nil, true, true ] ],
      kinds.values_at("gmail", "gcal", "drive", "drive-doc").map { [ it.label, it.signal, it.on_change, it.quiet ] }
    kinds.each_value do |kind|
      assert_equal "Google", kind.extension_title
      [ kind.label, kind.target_hint, kind.sample ].each { assert_no_match(/translation missing/i, it, kind.key) }
      assert_equal %w[ claude-code ], kind.read_tools.keys, "the one agent with proven connectors"
      assert kind.tools_for("claude-code").all? { it.start_with?("mcp__claude_ai_G") }
    end
  end

  test "names what its connectors are known to write with, its doors' own writing tools among them, on or off" do
    kinds = Source::Kind.all.select { it.extension == "google" }.index_by(&:key)
    doors = Brain::Extensions.registry.entries(:door).flat_map { it.attributes[:tools].to_a }.map { it.split("__").last }.reject { Brain::Extensions::ReadTool.reads?(it) }

    %w[ send_message reply forward create_draft trash_thread create_filter ].each { assert_includes kinds["gmail"].write_tools, it }
    assert_equal %w[ create_event update_event delete_event respond_to_event ], kinds["gcal"].write_tools
    assert_equal [ *kinds["drive"].write_tools, "update_doc" ], kinds["drive-doc"].write_tools
    turn_off "google"
    assert_empty doors - Source::Kind.write_tools
    assert_empty kinds.values.flat_map(&:write_tools) - Source::Kind.write_tools
  end

  test "names no read tool that is one of its doors' writing ones" do
    doors = Brain::Extensions.registry.manifest("google").doors.values.flat_map { it["tools"] }
    reads = Source::Kind.all.select { it.extension == "google" }.flat_map { it.tools_for("claude-code") }

    assert_equal %w[ mcp__claude_ai_Google_Docs__read_doc mcp__claude_ai_Google_Drive__download_file_content mcp__claude_ai_Google_Drive__get_file_metadata ],
      (doors & reads).sort
  end
end

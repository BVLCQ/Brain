require "test_helper"

# The kind of source `slack` reads (P4-13c, G-03, N-02), registered through the public API only. Brain never calls Slack: an
# agent reads it with its own connector's tools, and nobody has seen their names, so none ship (ADR-0019 item 26).
class Slack::SourcesTest < ActiveSupport::TestCase
  test "registers slack, with its words, its signal and how it is read, and no tool nobody has seen" do
    kind = Source::Kind.find("slack")

    assert_equal [ "slack", "Slack", "Slack", "Slack", nil, false, false, {} ],
      [ kind.extension, kind.label, kind.extension_title, kind.option, kind.signal, kind.on_change, kind.quiet, kind.read_tools ]
    [ kind.target_hint, kind.sample ].each { assert_no_match(/translation missing/i, it) }
    assert kind.toolless?
  end

  test "names what its connector is known to write with, for a round to be refused" do
    writes = Source::Kind.find("slack").write_tools

    %w[ slack_send_message slack_send_message_draft slack_schedule_message slack_create_canvas slack_update_canvas slack_add_reaction slack_complete_file_upload ].each { assert_includes writes, it }
    assert writes.all? { it.start_with?("slack_") }
  end

  test "declares no door, no host and no routine" do
    manifest = Brain::Extensions.registry.manifest("slack")

    assert_equal [ {}, [], [], [], "sources" ], [ manifest.doors, manifest.egress, manifest.routines, manifest.records, manifest.category ]
  end
end

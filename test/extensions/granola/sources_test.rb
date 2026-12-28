require "test_helper"

# The kind of source `granola` reads (P4-13c, G-03, G-07), registered through the public API only. Brain never calls Granola: an
# agent reads it with its own connector's tools, and nobody has seen their names, so none ship (ADR-0019 item 26).
class Granola::SourcesTest < ActiveSupport::TestCase
  test "registers granola, with its words, its signal and how it is read, and no tool nobody has seen" do
    kind = Source::Kind.find("granola")

    assert_equal [ "granola", "Granola", "Granola", "Granola", "meeting_happened", false, true, {} ],
      [ kind.extension, kind.label, kind.extension_title, kind.option, kind.signal, kind.on_change, kind.quiet, kind.read_tools ]
    [ kind.target_hint, kind.sample ].each { assert_no_match(/translation missing/i, it) }
    assert kind.toolless?
  end

  test "names what its connector is known to write with, for a round to be refused" do
    %w[ update_private_notes update_summary create_folder sign_out ].each { assert_includes Source::Kind.find("granola").write_tools, it }
  end

  test "declares no door, no host and no routine" do
    manifest = Brain::Extensions.registry.manifest("granola")

    assert_equal [ {}, [], [], [], "sources" ], [ manifest.doors, manifest.egress, manifest.routines, manifest.records, manifest.category ]
  end
end

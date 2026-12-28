require "test_helper"

# The kind of source `jira` reads (P4-13c, G-03, G-07), registered through the public API only. Brain never calls Jira: an
# agent reads it with its own connector's tools, and nobody has seen their names, so none ship (ADR-0019 item 26).
class Jira::SourcesTest < ActiveSupport::TestCase
  test "registers jira, with its words, its signal and how it is read, and no tool nobody has seen" do
    kind = Source::Kind.find("jira")

    assert_equal [ "jira", "Jira", "Jira", "Jira", "tracker_done", false, false, {} ],
      [ kind.extension, kind.label, kind.extension_title, kind.option, kind.signal, kind.on_change, kind.quiet, kind.read_tools ]
    [ kind.target_hint, kind.sample ].each { assert_no_match(/translation missing/i, it) }
    assert kind.toolless?
  end

  test "names what its connector is known to write with, Confluence and the rest of its server too, for a round to be refused" do
    writes = Source::Kind.find("jira").write_tools

    %w[ createJiraIssue editJiraIssue transitionJiraIssue addOrEditJiraIssueComment addCommentToJiraIssue deleteJiraIssue executeWrite executeDestructive
      updateConfluenceContent mergeBitbucketRepoPullRequest ].each { assert_includes writes, it }
  end

  test "declares no door, no host and no routine" do
    manifest = Brain::Extensions.registry.manifest("jira")

    assert_equal [ {}, [], [], [], "sources" ], [ manifest.doors, manifest.egress, manifest.routines, manifest.records, manifest.category ]
  end
end

require "test_helper"

# The kind of source `git_repos` reads (P4-13b, G-03, G-07): `github`, which Brain's own fetch reads and no agent does.
class GitRepos::SourcesTest < ActiveSupport::TestCase
  test "registers github: read on change, quiet when nothing is new, feeding pr_merged, with no agent's tools" do
    kind = Source::Kind.find("github")

    assert_equal [ "git_repos", "Repositório no GitHub", "Repositórios git", "pr_merged", true, true, {} ],
      [ kind.extension, kind.label, kind.extension_title, kind.signal, kind.on_change, kind.quiet, kind.read_tools ]
    [ kind.target_hint, kind.sample ].each { assert_no_match(/translation missing/i, it) }
  end
end

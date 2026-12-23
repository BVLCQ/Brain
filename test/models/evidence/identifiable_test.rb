require "test_helper"

# When two hard signals are one (D-11): the same source or the same thing it names, however written and whenever read again.
class Evidence::IdentifiableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "takes a source pulled again at another time for the same signal" do
    first, again = snapshot("slack-forno", "OBRA-12 Done"), snapshot("slack-forno", "OBRA-12 Done, visto de novo às 18h")

    assert_not_equal first, again
    assert_same_signal evidence("tracker_done", first), evidence("tracker_done", again)
    assert_not evidence("tracker_done", first).same_signal?(evidence("tracker_done", snapshot("jira-vitrine", "VIT-3 Done")))
  end

  # [ kind, details, details of the other, whether they are one ]
  [
    [ "tracker_done", { card: "OBRA-12" }, { card: "obra-12" }, true ],
    [ "tracker_done", { card: "OBRA-12" }, { card: "https://jira.example/browse/OBRA-12?atlOrigin=1" }, true ],
    [ "tracker_done", { card: "OBRA-12" }, { card: "OBRA-12\u2028(Done em 14/12)" }, true ],
    [ "tracker_done", { card: "OBRA-12" }, { card: "OBRA-121" }, false ],
    [ "tracker_done", { card: "OBRA-12" }, {}, true ],
    [ "tracker_done", {}, {}, true ],
    [ "pr_merged", { pr: "receitas-demo#7" }, { pr: "https://github.com/padaria/receitas-demo/pull/7" }, true ],
    [ "pr_merged", { pr: "receitas-demo#7" }, { pr: "PR 7" }, true ],
    [ "pr_merged", { pr: "receitas-demo#7" }, { pr: "https://git.example/padaria/receitas-demo/-/merge_requests/7" }, true ],
    [ "pr_merged", { pr: "receitas-demo#7" }, { pr: "receitas-demo#70" }, false ],
    [ "pr_merged", { pr: "receitas-demo#7" }, { pr: "vitrine-demo#7" }, false ],
    [ "pr_merged", { commit: "9b2e4d1" }, { commit: "9B2E4D1F00" }, true ],
    [ "pr_merged", { commit: "9b2e4d1" }, { commit: "1d4e2b9" }, false ],
    [ "pr_merged", { commit: "9b2e4d1" }, { pr: "receitas-demo#7" }, true ],
    [ "meeting_happened", {}, {}, true ]
  ].each do |kind, one, other, same|
    test "reads #{kind} #{one} and #{other} as #{same ? "one signal, whatever file each came in" : "two signals"}" do
      one, other = evidence(kind, originals(:receitas_natal), one), evidence(kind, originals(:planta_reforma), other)

      assert_equal [ same, same ], [ one.same_signal?(other), other.same_signal?(one) ]
    end
  end

  test "never takes one kind of signal for another, but by the source they share" do
    assert_not evidence("tracker_done", originals(:slack_forno)).same_signal?(evidence("meeting_happened", originals(:reuniao_obra)))
    assert_same_signal evidence("tracker_done", originals(:slack_forno)), evidence("meeting_happened", originals(:slack_forno))
  end

  test "finds the signal a proposal's words cite" do
    card = evidence("tracker_done", originals(:slack_forno), { card: "OBRA-12" })
    pull = evidence("pr_merged", originals(:planta_reforma), { pr: "receitas-demo#7", commit: "9b2e4d1" })

    [ "o card obra-12 está em Done", "vi em SRC-904" ].each { assert card.cited_in?(nil, it), it }
    [ "o card OBRA-121 está em Done", "SRC-0905", "", nil ].each { assert_not card.cited_in?(it), it.inspect }
    [ "PR #7 mesclado", "commit 9b2e4d1f00" ].each { assert pull.cited_in?(it), it }
    [ "PR #70 mesclado", "commit 1d4e2b9" ].each { assert_not pull.cited_in?(it), it }
  end

  private
    def snapshot(key, content)
      acting_as(:agent) { Original.snapshot(key:, content:, source: "slack") }
    end

    def evidence(kind, original, details = {})
      Evidence.new(kind:, original:, details:)
    end

    def assert_same_signal(one, other)
      assert one.same_signal?(other)
      assert other.same_signal?(one)
    end
end

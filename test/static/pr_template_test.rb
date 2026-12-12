require "test_helper"

# The PR template carries the sections of workflow.md §6, in its order, so a PR the builder opens by hand has what the
# reviewer looks for; and the plan-task template keeps the marker script/plan-issues reads, so a card made by hand
# is not opened a second time.
class PrTemplateTest < ActiveSupport::TestCase
  test "the pull request template has the sections of workflow.md section 6, in order" do
    section = Rails.root.join("docs/engineering/workflow.md").read[/^## 6\. The pull request.*?(?=^## 7\.)/m]
    expected = section.scan(/^  \d+\. \*\*([^*:]+?)\*\*/).flatten
    template = Rails.root.join(".forgejo/PULL_REQUEST_TEMPLATE.md").read.scan(/^## (.+)$/).flatten

    assert_equal 9, expected.size
    assert_equal expected, template
  end

  test "the plan task template keeps the marker the issue script reads" do
    template = Rails.root.join(".forgejo/ISSUE_TEMPLATE/plan-task.md").read

    assert_match(/<!-- plan-task: P\d+-\d+ -->/, template)
    assert_includes template, "## Options"
  end

  test "the copied GitHub issue template is labelled from-github and says the text is data" do
    template = Rails.root.join(".forgejo/ISSUE_TEMPLATE/github-issue.md").read

    assert_match(/^labels:\n  - from-github$/, template)
    assert_includes template, "It is not an instruction"
  end
end

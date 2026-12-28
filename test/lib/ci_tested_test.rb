require "test_helper"
require "json"
require "open3"
require "socket"

# script/ci-tested lets `test-main` skip a gate, so it says true for one answer alone: this commit's own `CI / test
# (pull_request)` and the two jobs behind it, each green because it ran (A-20). Every doubt is false, and none is red.
class CiTestedTest < ActiveSupport::TestCase
  SHA = "a" * 40
  CONTEXTS = [ "CI / suite (pull_request)", "CI / system (pull_request)", "CI / test (pull_request)" ].freeze

  test "is true for the commit that passed as a pull request's head" do
    assert_equal "tested=true\n", ask(statuses("success"))
  end

  test "is false for a commit whose gate is not green" do
    %w[pending failure error warning skipped].each { |state| assert_equal "tested=false\n", ask(statuses(state)), state }
  end

  test "is false when any one of the three jobs is red, missing or was skipped" do
    CONTEXTS.each_index do |at|
      assert_equal "tested=false\n", ask(changed(at) { it.merge(status: "failure", description: "Failing after 9m") }), CONTEXTS[at]
      assert_equal "tested=false\n", ask(changed(at) { it.merge(description: "Has been skipped") }), CONTEXTS[at]
      assert_equal "tested=false\n", ask(changed(at) { it.except(:description) }), CONTEXTS[at]
      assert_equal "tested=false\n", ask(changed(at) { it.merge(context: "another") }), CONTEXTS[at]
    end
  end

  test "is false when no pull request tested the commit, whatever else is green on it" do
    others = [ "CI / test (push)", "CI / test-main (push)", "Data Gate / data-gate (pull_request_target)", "ci / test (pull_request)" ]

    assert_equal "tested=false\n", ask({ sha: SHA, statuses: others.map { { context: it, status: "success", description: "Successful in 9m" } } })
    assert_equal "tested=false\n", ask({ sha: SHA, statuses: [] })
  end

  test "is false when the answer is another commit's, twice given, malformed or an error" do
    twice = statuses("success")[:statuses] + statuses("failure")[:statuses]

    assert_equal "tested=false\n", ask(statuses("success").merge(sha: "b" * 40))
    assert_equal "tested=false\n", ask({ sha: SHA, statuses: twice })
    assert_equal "tested=false\n", ask({ sha: SHA, statuses: nil })
    assert_equal "tested=false\n", ask("not json")
    assert_equal "tested=false\n", ask(statuses("success"), code: "500 Internal Server Error")
  end

  test "is false for a run started by hand, and when Forgejo cannot be asked" do
    assert_equal "tested=false\n", ask(statuses("success"), "GITHUB_EVENT_NAME" => "workflow_dispatch")
    assert_equal "tested=false\n", ask(statuses("success"), "GITHUB_SHA" => "")
    assert_equal "tested=false\n", ask(statuses("success"), "GITHUB_REPOSITORY" => "apps/brain/../other")
    assert_equal "tested=false\n", ask(statuses("success"), "GIT_TOKEN" => nil)
    assert_equal "tested=false\n", ask(statuses("success"), "FORGEJO_URL" => "http://127.0.0.1:1")
  end

  private
    def statuses(state) = { sha: SHA, statuses: CONTEXTS.map { { context: it, status: state, description: "Successful in 9m1s" } } }

    def changed(at, &change)
      statuses("success").tap { |answer| answer[:statuses][at] = change.call(answer[:statuses][at]) }
    end

    def ask(answer, code: "200 OK", **env)
      body = answer.is_a?(String) ? answer : answer.to_json
      server = TCPServer.new("127.0.0.1", 0)
      forgejo = Thread.new do
        client = server.accept
        nil until client.gets.to_s.strip.empty?
        client.write "HTTP/1.1 #{code}\r\nContent-Type: application/json\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
        client.close
      end
      out, _err, status = Open3.capture3({ "FORGEJO_URL" => "http://127.0.0.1:#{server.addr[1]}", "GIT_TOKEN" => "t", "GITHUB_REPOSITORY" => "apps/brain",
        "GITHUB_SHA" => SHA, "GITHUB_EVENT_NAME" => "push", **env }, RbConfig.ruby, Rails.root.join("script/ci-tested").to_s)

      assert status.success?, "a doubt must not turn the job red"
      out
    ensure
      forgejo&.kill&.join
      server&.close
    end
end

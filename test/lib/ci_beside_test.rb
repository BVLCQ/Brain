require "test_helper"
require "json"
require "open3"
require "socket"

# script/ci-beside is the last step of a PR's `test`, the one status the merge check reads: it is green only when the
# job beside it passed on the same commit, because it ran (A-20).
class CiBesideTest < ActiveSupport::TestCase
  SHA = "a" * 40
  CONTEXT = "CI / system (pull_request)"

  test "is green once the job beside passed, however long it took" do
    out, green = beside(status("pending", "Waiting to run"), status("pending", "Has started running"), status("success", "Successful in 11m"))

    assert green, out
    assert_match "Successful in 11m", out
  end

  test "is red at once when the job beside failed, was cut or was skipped" do
    [ %w[failure Failing], %w[error Cancelled], %w[warning Warning], [ "success", "Has been skipped" ], [ "success", nil ] ].each do |state, description|
      out, green = beside(status(state, description), status("success", "Successful in 11m"))

      assert_not green, [ state, description ].inspect
      assert_match "did not pass", out
    end
  end

  test "is red when no single result for this commit comes in time" do
    passed = status("success", "Successful in 11m")
    { "pending" => status("pending", "Waiting to run"), "none" => { sha: SHA, statuses: nil }, "another job's" => { sha: SHA, statuses: [ passed[:statuses].sole.merge(context: "CI / test (pull_request)") ] },
      "another commit's" => passed.merge(sha: "b" * 40), "doubled" => { sha: SHA, statuses: passed[:statuses] * 2 }, "malformed" => "not json" }.each do |name, answer|
      out, green = beside(answer, wait: 0.2)

      assert_not green, name
      assert_match "no result in time", out, name
    end
  end

  test "asks again after an answer that says nothing, and refuses to ask about no commit" do
    assert beside("not json", status("success", "Successful in 11m")).last
    assert_not beside(status("success", "Successful in 11m"), "HEAD_SHA" => "").last
    assert_not beside(status("success", "Successful in 11m"), "GITHUB_REPOSITORY" => "apps/brain/../other").last
  end

  private
    def status(state, description) = { sha: SHA, statuses: [ { context: CONTEXT, status: state, description: } ] }

    # Answers in turn, the last one for good.
    def beside(*answers, wait: 20, **env)
      server = TCPServer.new("127.0.0.1", 0)
      forgejo = Thread.new do
        loop do
          client = server.accept
          nil until client.gets.to_s.strip.empty?
          answer = answers.many? ? answers.shift : answers.first
          body = answer.is_a?(String) ? answer : answer.to_json
          client.write "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
          client.close
        end
      end
      out, status = Open3.capture2e({ "FORGEJO_URL" => "http://127.0.0.1:#{server.addr[1]}", "GIT_TOKEN" => "t", "GITHUB_REPOSITORY" => "apps/brain", "HEAD_SHA" => SHA,
        "WAIT" => wait.to_s, "EVERY" => "0.05", **env }, RbConfig.ruby, Rails.root.join("script/ci-beside").to_s, CONTEXT)
      [ out, status.success? ]
    ensure
      forgejo&.kill&.join
      server&.close
    end
end

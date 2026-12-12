require "test_helper"
require "open3"
require "socket"
require "tmpdir"
require "json"

# script/mirror publishes `main` and the version tags to the public mirror, behind the owner-data gate (A-11, A-07).
# Everything here is local: two bare repositories stand in for Forgejo's and the public one, and the private term
# list holds synthetic terms.
class MirrorTest < ActiveSupport::TestCase
  SCRIPT = Rails.root.join("script/mirror").to_s
  CANARY = "synthetic-canary-7d41c9e0"
  PLANTED = "synthetic-planted-name-Quasarcorp"
  IDENTITY = { "GIT_AUTHOR_NAME" => "marina-demo", "GIT_AUTHOR_EMAIL" => "marina-demo@example.com",
               "GIT_COMMITTER_NAME" => "marina-demo", "GIT_COMMITTER_EMAIL" => "marina-demo@example.com" }.freeze

  setup do
    @dir = Dir.mktmpdir("mirror-test")
    @work = File.join(@dir, "forgejo")
    @public = File.join(@dir, "public.git")
    @terms = File.join(@dir, "terms")
    File.write(@terms, "# synthetic\ncanary: #{CANARY}\n#{PLANTED}\n")

    git(@dir, "init", "-q", "--bare", "-b", "main", @public)
    git(@dir, "init", "-q", "-b", "main", @work)
    commit("one.md", "the bakery opens at six\n")
    git(@work, "push", "-q", @public, "main")
    commit("two.md", "the sourdough rests overnight\n")
  end

  teardown { FileUtils.remove_entry(@dir) }

  test "publishes main behind a clean gate and reads the mirror back" do
    out, status = mirror

    assert_equal 0, status.exitstatus, out
    assert_match(/the gate is clean/, out)
    assert_equal head, mirror_tip
  end

  test "pushes version tags of the published history and no other tag" do
    git(@work, "tag", "v3.0.0")
    git(@work, "tag", "scratch-tag")

    _out, status = mirror

    assert_equal 0, status.exitstatus
    tags = git(@public, "tag", "--list").split
    assert_equal [ "v3.0.0" ], tags
  end

  test "does not publish an annotated tag, whose message the gate does not scan, and says why" do
    git(@work, "tag", "-a", "v3.1.0", "-m", "release notes")
    git(@work, "tag", "v3.0.1")

    out, status = mirror

    assert_equal 0, status.exitstatus
    assert_equal [ "v3.0.1" ], git(@public, "tag", "--list").split
    assert_match(/tag v3\.1\.0 is annotated/, out)
  end

  test "dry run runs the gate and pushes nothing" do
    before = mirror_tip
    out, status = mirror("--dry-run")

    assert_equal 0, status.exitstatus, out
    assert_match(/dry run, nothing pushed/, out)
    assert_equal before, mirror_tip
  end

  test "refuses a range that holds the canary, pushes nothing and never prints the term" do
    before = mirror_tip
    commit("note.md", "remember #{CANARY} for later\n")

    out, status = mirror

    assert_equal 4, status.exitstatus, out
    assert_match(/REFUSED/, out)
    refute_includes out, CANARY
    assert_equal before, mirror_tip
  end

  test "refuses a term planted in an earlier commit of the range, even when a later one deletes it" do
    before = mirror_tip
    commit("note.md", "hello #{PLANTED}\n")
    git(@work, "rm", "-q", "note.md")
    git(@work, "commit", "-q", "-m", "Remove the note", env: IDENTITY)

    out, status = mirror

    assert_equal 4, status.exitstatus, out
    refute_includes out.downcase, PLANTED.downcase
    assert_equal before, mirror_tip
  end

  test "stops when the private term list is missing instead of publishing" do
    before = mirror_tip
    out, status = mirror("--terms", File.join(@dir, "absent"))

    assert_equal 1, status.exitstatus, out
    assert_equal before, mirror_tip
  end

  test "never forces: a mirror that moved on its own is an error" do
    other = File.join(@dir, "other")
    git(@dir, "clone", "-q", @public, other)
    File.write(File.join(other, "stray.md"), "someone else\n")
    git(other, "add", ".")
    git(other, "commit", "-q", "-m", "Stray commit", env: IDENTITY)
    git(other, "push", "-q", "origin", "main")
    stray = mirror_tip

    out, status = mirror

    assert_equal 1, status.exitstatus, out
    assert_match(/never forces/, out)
    assert_equal stray, mirror_tip
  end

  test "says there is nothing to do when the mirror is already at main" do
    git(@work, "push", "-q", @public, "main")

    out, status = mirror

    assert_equal 0, status.exitstatus, out
    assert_match(/already at/, out)
  end

  test "waits while the tests of main are pending and publishes nothing" do
    before = mirror_tip
    with_status_server("pending") do |url|
      out, status = mirror("--status-url", url)

      assert_equal 0, status.exitstatus, out
      assert_match(/waiting/, out)
    end
    assert_equal before, mirror_tip
  end

  test "refuses to publish a red main" do
    before = mirror_tip
    with_status_server("failure") do |url|
      out, status = mirror("--status-url", url)

      assert_equal 1, status.exitstatus, out
      assert_match(/nothing is published from a red main/, out)
    end
    assert_equal before, mirror_tip
  end

  test "publishes once the tests of main are green" do
    with_status_server("success") do |url|
      out, status = mirror("--status-url", url)

      assert_equal 0, status.exitstatus, out
    end
    assert_equal head, mirror_tip
  end

  private
    def mirror(*extra)
      args = [ "--publish-url", @public, "--terms", @terms, "--root", @work ]
      extra.each_slice(2) { |flag, value| args.delete(flag) && args.delete(value) if flag == "--terms" }
      out, err, status = Open3.capture3(IDENTITY, "ruby", SCRIPT, *args, *extra)
      [ out + err, status ]
    end

    def commit(path, content)
      File.write(File.join(@work, path), content)
      git(@work, "add", path)
      git(@work, "commit", "-q", "-m", "Add #{path}", env: IDENTITY)
    end

    def head = git(@work, "rev-parse", "HEAD").strip

    def mirror_tip = git(@public, "rev-parse", "refs/heads/main").strip

    def git(dir, *args, env: {})
      out, err, status = Open3.capture3(IDENTITY.merge(env), "git", "-C", dir, *args)
      assert status.success?, "git #{args.join(' ')} failed: #{err}"
      out
    end

    # A one-route HTTP server answering Forgejo's combined-status shape for the tests of main.
    def with_status_server(state)
      server = TCPServer.new("127.0.0.1", 0)
      thread = Thread.new do
        loop do
          client = server.accept
          while (line = client.gets) && line != "\r\n"; end
          body = JSON.generate("state" => state, "statuses" => [ { "id" => 1, "context" => "CI / test-main (push)", "status" => state } ])
          client.write "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
          client.close
        end
      rescue IOError
        nil
      end
      yield "http://127.0.0.1:#{server.addr[1]}/status"
    ensure
      server&.close
      thread&.kill
    end
end

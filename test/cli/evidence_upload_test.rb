require "test_helper"
require "stringio"
require "tmpdir"

load Rails.root.join("script/evidence/upload").to_s

# script/evidence/upload attaches evidence to the Forgejo PR and prints the Markdown for its body. No real network:
# WebMock stands in for Forgejo, with the shapes its attachments API answers.
class EvidenceUploadTest < ActiveSupport::TestCase
  API = "http://forgejo.test/api/v1"
  ASSETS = "#{API}/repos/apps/brain/issues/12/assets"
  ENV_VARS = { "FORGEJO_API_URL" => API, "FORGEJO_REPOSITORY" => "apps/brain", "FORGEJO_TOKEN" => "fj_secret" }.freeze

  setup { @dir = Dir.mktmpdir("evidence") }
  teardown { FileUtils.remove_entry(@dir) }

  test "uploads each file as a multipart attachment and prints the Markdown of the PR's evidence" do
    shot = file("after-desktop-light-review-queue.png", "png-bytes")
    video = file("review-queue.webm", "webm-bytes")
    upload = stub_request(:post, /#{Regexp.escape(ASSETS)}\?name=/).to_return { |req| json(asset_for(req)) }
    stub_listing_after(
      asset("before-desktop-light-review-queue.png", 4), asset("after-desktop-light-review-queue.png", 9), asset("review-queue.webm", 10)
    )

    status, out, err = run_upload("12", shot, video)

    assert_equal 0, status
    assert_requested upload, times: 2
    assert_requested(:post, "#{ASSETS}?name=after-desktop-light-review-queue.png") do |req|
      req.headers["Authorization"] == "token fj_secret" &&
        req.headers["Content-Type"].start_with?("multipart/form-data; boundary=") &&
        req.body.include?('name="attachment"; filename="after-desktop-light-review-queue.png"') &&
        req.body.include?("png-bytes")
    end
    assert_includes out, "| Tela | Antes | Depois |"
    assert_includes out, "| review-queue · desktop · claro | ![](http://forgejo.test/attachments/before-desktop-light-review-queue.png) | ![](http://forgejo.test/attachments/after-desktop-light-review-queue.png) |"
    assert_includes out, "Vídeo: [review-queue.webm](http://forgejo.test/attachments/review-queue.webm)"
    assert_match(/Uploaded: .* \(\d+ B\)/, err)
    refute_includes out + err, "fj_secret"
  end

  test "replaces an attachment of the same name, so a re-run leaves one file" do
    stub_listing([ asset("after-mobile-dark-home.png", 5, id: 77) ])
    delete = stub_request(:delete, "#{ASSETS}/77").to_return(status: 204)
    stub_request(:post, /#{Regexp.escape(ASSETS)}\?name=/).to_return { |req| json(asset_for(req)) }

    status, = run_upload("12", file("after-mobile-dark-home.png", "x"))

    assert_equal 0, status
    assert_requested delete, times: 1
  end

  test "lists a screen with only one side, and a file that is neither image nor video, as such" do
    stub_listing_after(asset("after-mobile-dark-home.png", 5), asset("after-tablet-light-board.png", 4), asset("notes.log", 3))
    stub_request(:post, /#{Regexp.escape(ASSETS)}\?name=/).to_return { |req| json(asset_for(req)) }

    status, out, err = run_upload("12", file("notes.log", "x"))

    assert_equal 0, status, err

    assert_includes out, "| home · mobile · escuro | — | ![](http://forgejo.test/attachments/after-mobile-dark-home.png) |"
    assert_includes out, "| board · tablet · claro | — | ![](http://forgejo.test/attachments/after-tablet-light-board.png) |"
    assert_includes out, "- [notes.log](http://forgejo.test/attachments/notes.log)"
  end

  test "refuses a file name that is not plain, before it touches the network" do
    status, _, err = run_upload("12", file("a b.png", "x"), file("ok.png", "x"))

    assert_equal 1, status
    assert_match(/Invalid evidence file name/, err)
    assert_not_requested :any, /forgejo\.test/
  end

  test "refuses a missing file and a PR number that is not a number" do
    status, _, err = run_upload("12", File.join(@dir, "missing.png"))
    assert_equal 1, status
    assert_match(/File not found/, err)

    status, _, err = run_upload("twelve", file("a.png", "x"))
    assert_equal 2, status
    assert_match(/Usage/, err)
  end

  test "reports a refusal from Forgejo without its body or the token" do
    stub_request(:get, ASSETS).to_return(status: 403, body: "secret detail fj_secret")

    status, out, err = run_upload("12", file("a.png", "x"))

    assert_equal 1, status
    assert_match(/Forgejo answered 403 to GET/, err)
    refute_includes out + err, "secret detail"
    refute_includes out + err, "fj_secret"
  end

  test "reads the API and the repository from origin, https or ssh, so no host is written in the script" do
    {
      "https://git.example.test/apps/brain.git" => [ "https://git.example.test", "apps/brain" ],
      "https://user@git.example.test:3300/apps/brain" => [ "https://git.example.test:3300", "apps/brain" ],
      "http://127.0.0.1:3300/apps/brain.git" => [ "http://127.0.0.1:3300", "apps/brain" ],
      "ssh://git@git.example.test:2222/apps/brain.git" => [ "https://git.example.test", "apps/brain" ],
      "git@git.example.test:apps/brain.git" => [ "https://git.example.test", "apps/brain" ]
    }.each { |url, expected| assert_equal expected, EvidenceUpload.parse_remote(url), url }
    assert_raises(EvidenceUpload::Error) { EvidenceUpload.parse_remote("not a url") }
  end

  test "an http origin on a port keeps its scheme and port, for the API and for git credential, which never prompts" do
    with_origin("http://127.0.0.1:3300/apps/brain.git") do |log|
      api, repo = EvidenceUpload.target({})

      assert_equal [ "http://127.0.0.1:3300/api/v1", "apps/brain" ], [ api, repo ]
      assert_equal "fj_from_git", EvidenceUpload.token({}, api)
      asked = File.read(log)
      assert_includes asked, "prompt=0\n"
      assert_includes asked, "protocol=http\n"
      assert_includes asked, "host=127.0.0.1:3300\n"
    end
  end

  private
    # A scratch repository whose origin is url, read through GIT_DIR, and a git whose only credential helper writes
    # what it was asked (and GIT_TERMINAL_PROMPT) to the log it yields, then answers with a token.
    def with_origin(url)
      Dir.mktmpdir("origin") do |dir|
        system("git", "init", "-q", dir, exception: true)
        system("git", "-C", dir, "remote", "add", "origin", url, exception: true)
        log = File.join(dir, "credential.log")
        helper = %(!f() { echo "prompt=$GIT_TERMINAL_PROMPT" > "#{log}"; cat >> "#{log}"; printf "username=brain\\npassword=fj_from_git\\n"; }; f)
        vars = { "GIT_DIR" => File.join(dir, ".git"), "GIT_CONFIG_NOSYSTEM" => "1", "GIT_CONFIG_GLOBAL" => File::NULL,
                 "GIT_CONFIG_COUNT" => "2", "GIT_CONFIG_KEY_0" => "credential.helper", "GIT_CONFIG_VALUE_0" => "",
                 "GIT_CONFIG_KEY_1" => "credential.helper", "GIT_CONFIG_VALUE_1" => helper, "GIT_TERMINAL_PROMPT" => nil }
        before = vars.keys.to_h { |key| [ key, ENV[key] ] }
        begin
          ENV.update(vars)
          yield log
        ensure
          ENV.update(before)
        end
      end
    end

    def run_upload(pr, *files)
      out, err = StringIO.new, StringIO.new
      status = EvidenceUpload.main([ pr, *files ], ENV_VARS, out: out, err: err)
      [ status, out.string, err.string ]
    end

    def file(name, content)
      path = File.join(@dir, name)
      File.binwrite(path, content)
      path
    end

    def asset(name, size, id: SecureRandom.random_number(1000))
      { "id" => id, "name" => name, "size" => size, "browser_download_url" => "http://forgejo.test/attachments/#{name}" }
    end

    def asset_for(req)
      name = req.uri.query_values.fetch("name")
      asset(name, req.body.bytesize)
    end

    def json(body) = { status: 200, headers: { "Content-Type" => "application/json" }, body: JSON.generate(body) }

    def stub_listing(assets) = stub_request(:get, ASSETS).to_return(json(assets))

    # The first listing is what the PR holds before the run; the second, what it holds after.
    def stub_listing_after(*assets) = stub_request(:get, ASSETS).to_return(json([])).then.to_return(json(assets))
end

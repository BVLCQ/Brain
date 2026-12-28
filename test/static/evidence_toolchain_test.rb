require "test_helper"
require "json"
require "open3"
require "socket"
require "tmpdir"

class EvidenceToolchainTest < ActiveSupport::TestCase
  EVIDENCE_DIR = Rails.root.join("script/evidence")
  CAPTURE = EVIDENCE_DIR.join("capture").to_s
  UPLOAD = EVIDENCE_DIR.join("upload").to_s
  SETUP = EVIDENCE_DIR.join("setup").to_s
  SMOKE = Rails.root.join("test/evidence/smoke.json")

  teardown do
    @server&.close
    @thread&.kill
  end

  test "keeps Playwright isolated under script/evidence and gitignored" do
    assert File.executable?(SETUP)
    assert EVIDENCE_DIR.join("install-wizard").executable?
    assert File.executable?(CAPTURE)
    assert File.executable?(UPLOAD)
    assert EVIDENCE_DIR.join("mise.toml").exist?
    assert EVIDENCE_DIR.join("package.json").exist?
    assert EVIDENCE_DIR.join("package-lock.json").exist?

    assert_match(/^node\s*=/, EVIDENCE_DIR.join("mise.toml").read)
    refute_match(/^node\s*=/, Rails.root.join("mise.toml").read, "root mise.toml must stay Ruby-only")

    gitignore = Rails.root.join(".gitignore").read
    assert_includes gitignore, ".worktrees/"
    assert_includes gitignore, "/tmp/evidence/"
    assert_includes gitignore, "/script/evidence/node_modules/"

    smoke = JSON.parse(SMOKE.read)
    assert_equal "smoke", smoke["name"]
    assert_equal %w[desktop mobile], smoke["viewports"]
    assert_equal %w[light dark], smoke["themes"]
    assert_equal true, smoke["video"]
    assert_includes smoke["steps"].map { |s| s["goto"] }, "/up"
  end

  test "upload refuses bad file names, non-numeric PR numbers, and missing files" do
    Dir.mktmpdir do |dir|
      bad_name = File.join(dir, "bad name!.png")
      File.write(bad_name, "png")
      _out, err, status = Open3.capture3(UPLOAD, "42", bad_name)
      refute status.success?, "upload must refuse bad file names"
      assert_match(/Invalid evidence file name/i, err)

      good_name = File.join(dir, "after-desktop-light-up.png")
      File.write(good_name, "png")
      _out, err, status = Open3.capture3(UPLOAD, "not-a-pr", good_name)
      refute status.success?, "upload must refuse non-numeric PR number"
      assert_match(/Usage:/i, err)

      _out, err, status = Open3.capture3(UPLOAD, "42", File.join(dir, "missing.png"))
      refute status.success?, "upload must refuse missing files"
      assert_match(/File not found/i, err)
    end
  end

  test "capture exits non-zero on a missing scenario" do
    _out, _err, status = Open3.capture3(CAPTURE, "/nonexistent/scenario.json", "--head", "http://127.0.0.1:1")
    refute status.success?, "capture must exit non-zero on missing scenario"
  end

  test "capture exits non-zero on a failed assertion" do
    needs_playwright

    port = serve
    Dir.mktmpdir do |dir|
      scenario_path = File.join(dir, "failing.json")
      out_dir = File.join(dir, "out")
      File.write(scenario_path, JSON.generate({
        name: "failing-smoke",
        viewports: [ "desktop" ],
        themes: [ "light" ],
        video: false,
        steps: [
          { goto: "/up" },
          { expect_text: "Texto que nao existe", timeout: 600 }
        ]
      }))

      _out, err, status = Open3.capture3(CAPTURE, scenario_path, "--head", "http://127.0.0.1:#{port}", "--out", out_dir)
      refute status.success?, "capture must exit non-zero on a failed assertion"
      assert_match(/Evidence capture failed/i, err)

      report = JSON.parse(File.read(File.join(out_dir, "report.json")))
      assert_equal false, report["ok"]
      assert_equal false, report.dig("runs", 0, "assertions", 0, "ok")
    end
  end

  # The launcher's link makes whoever opens it the owner (spec/01 §8), and what capture writes is published (P8-08).
  test "capture signs in by the launcher's link, once, and writes its code nowhere, not even when it does not open" do
    needs_playwright

    port = serve("/session/new?code=#{CODE}" => "/configuracao/inicio")
    closed = TCPServer.new("127.0.0.1", 0).then { |server| server.addr[1].tap { server.close } }

    out, status, report = capture_by_link("http://127.0.0.1:#{port}/session/new?code=#{CODE}", port)
    assert status.success?, out
    assert_not_includes out + report, CODE

    page = Pathname(Dir.mktmpdir).join("launch-1.html").tap { it.write(%(<meta http-equiv="refresh" content="0;url=http://127.0.0.1:#{port}/session/new?code=#{CODE}">)) }
    out, status, report = capture_by_link("file://#{page}", port)
    assert status.success?, out
    assert_not_includes out + report, CODE

    out, status, report = capture_by_link("http://127.0.0.1:#{port}/session/new?code=outro", port)
    assert_not status.success?
    assert_includes report, "link ended on /session/new, not on /configuracao/inicio"

    out, status, report = capture_by_link("http://127.0.0.1:#{closed}/session/new?code=#{CODE}", closed)
    assert_not status.success?
    assert_includes report, "[one-time code]"
    assert_not_includes out + report, CODE

    out, status, = capture_by_link("http://127.0.0.1:#{port}/session/new?code=#{CODE}", port, themes: %w[light dark])
    assert_not status.success?
    assert_includes out, "good for one sign-in"
  end

  private
    CODE = "aB3" * 14 + "x"

    def needs_playwright
      skip "Playwright is not installed here: script/evidence/setup" unless playwright_installed?
    end

    def playwright_installed?
      browsers = ENV.fetch("PLAYWRIGHT_BROWSERS_PATH", File.expand_path("~/.local/share/brain-evidence/browsers"))
      EVIDENCE_DIR.join("node_modules/playwright").directory? && Dir.exist?(browsers) && !Dir.children(browsers).empty?
    end

    # A page for every address, but for those of `redirects`; it goes with the test.
    def serve(redirects = {})
      @server = TCPServer.new("127.0.0.1", 0)
      @thread = Thread.new do
        loop do
          client = @server.accept
          path = client.gets.to_s.split[1]
          while (line = client.gets) && line != "\r\n" && line != "\n"
          end
          body = "<!doctype html><html><body><h1>Forno &amp; Farinha</h1></body></html>"
          head = redirects[path] ? "302 Found\r\nLocation: #{redirects[path]}" : "200 OK"
          client.write("HTTP/1.1 #{head}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
          client.close
        end
      rescue IOError, SystemCallError
        nil
      end
      @server.addr[1]
    end

    def capture_by_link(link, port, themes: %w[light])
      Dir.mktmpdir do |dir|
        scenario, file = File.join(dir, "link.json"), File.join(dir, "link")
        File.write(file, "#{link}\n")
        File.write(scenario, JSON.generate({ name: "link", viewports: %w[desktop], themes:, steps: [ { sign_in: "/configuracao/inicio" }, { expect_text: "Forno & Farinha" } ] }))
        out, status = Open3.capture2e(CAPTURE, scenario, "--head", "http://127.0.0.1:#{port}", "--link", file, "--out", File.join(dir, "out"))
        assert_not File.exist?(file), "the link outlived its use" if themes.one?
        [ out, status, File.exist?(File.join(dir, "out/report.json")) ? File.read(File.join(dir, "out/report.json")) : "" ]
      end
    end
end

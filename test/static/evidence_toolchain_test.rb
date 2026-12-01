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

  test "keeps Playwright isolated under script/evidence and gitignored" do
    assert File.executable?(SETUP)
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

  test "capture exits non-zero on missing scenario or failed assertion" do
    _out, _err, status = Open3.capture3(CAPTURE, "/nonexistent/scenario.json", "--head", "http://127.0.0.1:1")
    refute status.success?, "capture must exit non-zero on missing scenario"

    browsers_dir = ENV.fetch("PLAYWRIGHT_BROWSERS_PATH", File.expand_path("~/.local/share/brain-evidence/browsers"))
    playwright_installed = EVIDENCE_DIR.join("node_modules/playwright").directory? && Dir.exist?(browsers_dir) && !Dir.children(browsers_dir).empty?
    return unless playwright_installed

    server = TCPServer.new("127.0.0.1", 0)
    port = server.addr[1]
    thread = Thread.new do
      loop do
        client = server.accept
        request_line = client.gets
        break unless request_line

        while (line = client.gets) && line != "\r\n" && line != "\n"
        end
        body = "<!doctype html><html><body><h1>Forno &amp; Farinha</h1></body></html>"
        client.write("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
        client.close
      end
    rescue IOError, Errno::EBADF
      nil
    end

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
  ensure
    server&.close
    thread&.kill
  end
end

require "test_helper"
require_relative "../../../support/fake_launcher_runner"

# Focusing the open Brain on macOS (spec/08 §3 step 3). Brain 2's opener cases (tests/test_open_url.py, 2.65.1), with the
# runner faked as Brain 2 faked subprocess.run: no test touches a real browser or the owner's tabs.
class Brain::Launcher::MacBrowsersTest < ActiveSupport::TestCase
  PREFIX = "http://127.0.0.1:8791/"
  CHROME_PS = "  111 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome\n  222 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome\n"

  setup { @home = Pathname(Dir.mktmpdir("brain-browsers-")) }
  teardown { FileUtils.rm_rf(@home) }

  test "focuses the Brain tab in a running browser, asking the process by its pid, with the script on stdin" do
    runner = fake(pids: { "Safari" => "4242" }) { |script| script_for(script)[:pid] == 4242 ? "focused" : "" }

    assert_equal :focused, browsers(runner).focus(prefix: PREFIX)

    script = osascripts(runner).first
    assert_equal %w[ osascript -l JavaScript ], script.argv, "the script goes on stdin, never on the command line"
    assert_equal({ pid: 4242, mode: "focus", prefix: PREFIX, target: nil, signedOutTitle: nil }, script_for(script.stdin))
    assert_includes script.stdin, "applicationWithProcessIdentifier"
    assert_not_includes script.stdin, "tell application"
  end

  test "answers nil when no running browser has a Brain tab" do
    runner = fake(pids: { "Safari" => "4242" }) { "" }

    assert_nil browsers(runner).focus(prefix: PREFIX)
  end

  test "never launches a browser that is closed: no script runs without a process" do
    runner = fake(pids: {}) { flunk "a script ran with no browser open" }

    assert_nil browsers(runner).focus(prefix: PREFIX)
    assert_empty osascripts(runner)
  end

  test "falls back when the owner denied automation or osascript timed out" do
    runner = fake(pids: { "Google Chrome" => "4242" }) { Brain::Launcher::Runner::Result.failed }

    assert_nil browsers(runner).focus(prefix: PREFIX)
  end

  test "finds the tab in a browser that is not the default one" do
    runner = fake(pids: { "Safari" => "101", "Google Chrome" => "202" }, default: "com.apple.safari") do |script|
      script_for(script)[:pid] == 202 ? "focused" : ""
    end

    assert_equal :focused, browsers(runner).focus(prefix: PREFIX)
    assert_equal [ 101, 202 ], osascripts(runner).map { script_for(it.stdin)[:pid] }
    assert_includes osascripts(runner).last.stdin, '"activeTabIndex"'
  end

  test "asks the default browser first" do
    runner = fake(pids: { "Safari" => "101", "Microsoft Edge" => "303" }, default: "com.microsoft.edgemac") { "focused" }

    assert_equal :focused, browsers(runner).focus(prefix: PREFIX)
    assert_equal [ "pgrep", "-x", "Microsoft Edge" ], runner.commands("pgrep").first.argv
    assert_equal [ 303 ], osascripts(runner).map { script_for(it.stdin)[:pid] }
  end

  # The defect of Brain 2 2.65.1: the owner's Chrome and an automation Chrome are two processes with one name.
  test "asks every instance of a browser by pid, and finds the tab in the second" do
    runner = fake(pids: { "Google Chrome" => "111\n222" }, ps: CHROME_PS) { |script| script_for(script)[:pid] == 222 ? "focused" : "" }

    assert_equal :focused, browsers(runner).focus(prefix: PREFIX)
    assert_equal [ 111, 222 ], osascripts(runner).map { script_for(it.stdin)[:pid] }
    osascripts(runner).each { assert_not_includes it.stdin, "Google Chrome", "the target is the process, not the name" }
  end

  test "skips a headless instance, which has no window, even when it holds the tab" do
    headless = "  111 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome --headless=new --user-data-dir=/x\n  222 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome\n"
    runner = fake(pids: { "Google Chrome" => "111\n222" }, ps: headless) { "focused" }

    assert_equal :focused, browsers(runner).focus(prefix: PREFIX)
    assert_equal [ 222 ], osascripts(runner).map { script_for(it.stdin)[:pid] }

    only_headless = fake(pids: { "Google Chrome" => "111" }, ps: headless) { "focused" }
    assert_nil browsers(only_headless).focus(prefix: PREFIX)
    assert_empty osascripts(only_headless)
  end

  test "reports a Brain tab whose session is gone, so the caller can send that tab a new code" do
    runner = fake(pids: { "Google Chrome" => "222" }) { "signed-out" }

    assert_equal [ :signed_out, "chromium", "222" ], browsers(runner).focus(prefix: PREFIX, signed_out_title: "Entre pelo ícone do Brain")
    assert_equal "Entre pelo ícone do Brain", script_for(osascripts(runner).first.stdin)[:signedOutTitle]
  end

  test "points that same tab at the session link, which travels inside the script and never on a command line" do
    runner = fake(pids: {}) { "focused" }
    link = "#{PREFIX}session/new?code=#{"c" * 43}"

    assert browsers(runner).navigate("chromium", "222", prefix: PREFIX, url: link)

    script = osascripts(runner).sole
    assert_equal({ pid: 222, mode: "set", prefix: PREFIX, target: link, signedOutTitle: nil }, script_for(script.stdin))
    assert_not_includes runner.argv_text, "c" * 43
  end

  test "opens a link in the default browser through Launch Services, on stdin" do
    runner = fake(pids: {}) { "ok" }
    link = "#{PREFIX}session/new?code=#{"d" * 43}"

    assert browsers(runner).open_url(link)
    assert_includes osascripts(runner).sole.stdin, "NSWorkspace.sharedWorkspace.openURL"
    assert_includes osascripts(runner).sole.stdin, link.to_json
    assert_not_includes runner.argv_text, "d" * 43
  end

  test "uses each family's own script: the current tab in Safari, the active tab index in the Chrome family" do
    safari = Brain::Launcher::MacBrowsers.find_tab_script("safari", pid: 1, mode: "focus", prefix: PREFIX)
    chromium = Brain::Launcher::MacBrowsers.find_tab_script("chromium", pid: 1, mode: "focus", prefix: PREFIX)

    assert_includes safari, '"currentTab"'
    assert_includes safari, '"miniaturized"'
    assert_includes chromium, '"activeTabIndex"'
    assert_includes chromium, '"minimized"'
    [ safari, chromium ].each { assert_not_includes it, "tell application" }
  end

  test "finds the installed app of this Brain: a Chrome or Edge web app by its start URL, a Safari one by its name" do
    chrome = app_shim("Chrome Apps.localized/Brain 3.app")
    app_shim("Chrome Apps.localized/Outra.app")
    safari = app_shim("Brain 3.app")
    runner = fake(pids: {}) do |_, argv|
      case argv
      in [ "plutil", "-extract", "CrAppModeShortcutURL", *, path ] then path.include?("Brain 3.app") ? "http://127.0.0.1:8791/" : "https://example.test/"
      in [ "plutil", "-extract", "CFBundleIdentifier", *, path ] then path == safari.join("Contents/Info.plist").to_s ? "com.apple.Safari.WebApp.1234" : nil
      in [ "plutil", "-extract", "CFBundleName", * ] then "Brain 3"
      else nil
      end
    end

    assert_equal chrome, browsers(runner).installed_app(origin: "http://127.0.0.1:8791", names: [ "Brain", "Brain 3" ])

    FileUtils.rm_rf(chrome)
    assert_equal safari, browsers(runner).installed_app(origin: "http://127.0.0.1:8791", names: [ "Brain", "Brain 3" ])
    assert_nil browsers(runner).installed_app(origin: "http://127.0.0.1:8790", names: [ "Outro" ])
  end

  test "compiles every script it sends, on macOS" do
    skip "osacompile exists only on macOS" unless (osacompile = tool("osacompile"))

    runner = fake(pids: {}) { "ok" }
    browsers = browsers(runner)
    browsers.open_url("#{PREFIX}session/new?code=x")
    browsers.open_in_app(@home.join("Brain 3.app"), "#{PREFIX}session/new?code=x")
    scripts = osascripts(runner).map(&:stdin) + %w[ safari chromium ].flat_map do |family|
      %w[ focus set ].map { Brain::Launcher::MacBrowsers.find_tab_script(family, pid: 1, mode: it, prefix: PREFIX, target: "#{PREFIX}x", signed_out_title: "Entre") }
    end

    scripts.each_with_index do |script, index|
      source = @home.join("script-#{index}.js").tap { it.write(script) }
      _out, err, status = Open3.capture3(osacompile, "-l", "JavaScript", "-o", @home.join("script-#{index}.scpt").to_s, source.to_s)
      assert status.success?, "script #{index}: #{err}"
    end
  end

  private
    def browsers(runner) = Brain::Launcher::MacBrowsers.new(runner:, home: @home)

    # pgrep answers from `pids`, ps from `ps`, plutil names the default browser, and osascript asks the block.
    def fake(pids:, ps: "", default: nil, &osascript)
      FakeLauncherRunner.new do |argv, stdin|
        case argv.first
        when "pgrep" then pids[argv.last]
        when "ps" then ps
        when "osascript" then osascript.call(stdin, argv)
        when "plutil"
          if argv[2] == "LSHandlers"
            default && [ { "LSHandlerURLScheme" => "https", "LSHandlerRoleAll" => default } ].to_json
          else
            osascript.call(nil, argv)
          end
        end
      end
    end

    def osascripts(runner) = runner.commands("osascript")

    def script_for(script) = JSON.parse(script[/var a = (\{.*\});/, 1], symbolize_names: true)

    def app_shim(path)
      @home.join("Applications", path).tap { it.join("Contents").mkpath }
    end

    def tool(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).map { File.join(it, name) }.find { File.executable?(it) }
    end
end

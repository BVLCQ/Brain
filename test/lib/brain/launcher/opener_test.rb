require "test_helper"
require_relative "../../../support/fake_launcher_runner"

# `brain open`, what the icon runs (spec/08 §3; B-03, Q-12): the service first, an update check that never holds the
# opening up, then the open Brain brought forward or a one-time session link handed over out of sight (spec/01 §8).
class Brain::Launcher::OpenerTest < ActiveSupport::TestCase
  # Stands in for MacBrowsers: records what the opener asked, answers what the test says.
  class FakeBrowsers
    attr_reader :asked

    def initialize(focus: nil, app: nil, opens: true, navigates: opens)
      @focus, @app, @opens, @navigates, @asked = focus, app, opens, navigates, []
    end

    def focus(prefix:, signed_out_title:) = (@asked << [ :focus, prefix, signed_out_title ]) && @focus
    def navigate(family, pid, prefix:, url:) = (@asked << [ :navigate, family, pid, url ]) && @navigates
    def installed_app(origin:, names:) = (@asked << [ :installed_app, origin, names ]) && @app
    def open_in_app(app, url) = (@asked << [ :open_in_app, app, url ]) && @opens
    def open_url(url) = (@asked << [ :open_url, url ]) && @opens
  end

  setup do
    @home = Pathname(Dir.mktmpdir("brain-opener-"))
    @out = StringIO.new
    @err = StringIO.new
  end

  teardown { FileUtils.rm_rf(@home) }

  test "brings the open Brain forward on macOS and mints no code" do
    browsers = FakeBrowsers.new(focus: :focused)

    assert_equal 0, open(:macos, browsers:)
    assert_equal [ [ :focus, "http://127.0.0.1:8794/", "Entre pelo ícone do Brain" ] ], browsers.asked
    assert_not data.join("launch-code").exist?
    assert_equal "Brain em primeiro plano.\n", @out.string
  end

  test "sends a Brain tab whose session is gone to a one-time link, minted for the owner alone" do
    browsers = FakeBrowsers.new(focus: [ :signed_out, "chromium", "222" ])

    assert_equal 0, open(:macos, browsers:)
    _, family, pid, link = browsers.asked.last
    assert_equal [ "chromium", "222" ], [ family, pid ]
    code = link[%r{\Ahttp://127\.0\.0\.1:8794/session/new\?code=([A-Za-z0-9]{43})\z}, 1]
    assert code, link
    assert_equal code, data.join("launch-code").read
    assert_equal 0o600, data.join("launch-code").stat.mode & 0o777
    assert_not_includes @out.string + @err.string, code
  end

  test "opens the default browser on the link when the signed-out tab cannot be sent to it" do
    browsers = FakeBrowsers.new(focus: [ :signed_out, "chromium", "222" ], navigates: false)

    assert_equal 0, open(:macos, browsers:)
    assert_equal [ :focus, :navigate, :open_url ], browsers.asked.map(&:first)
    assert_equal browsers.asked[1].last, browsers.asked.last.last
    assert_equal browsers.asked.last.last[/code=(\w+)\z/, 1], data.join("launch-code").read
  end

  test "opens the installed app's window on a session link when there is one, and the default browser otherwise" do
    app = @home.join("Applications/Chrome Apps.localized/Brain 3.app")
    with_app = FakeBrowsers.new(app:)
    assert_equal 0, open(:macos, browsers: with_app)
    assert_equal [ :installed_app, "http://127.0.0.1:8794", [ "Brain 3" ] ], with_app.asked[1]
    assert_equal :open_in_app, with_app.asked.last.first
    assert_equal app, with_app.asked.last[1]

    without = FakeBrowsers.new
    assert_equal 0, open(:macos, browsers: without)
    assert_equal :open_url, without.asked.last.first
    assert_match %r{/session/new\?code=[A-Za-z0-9]{43}\z}, without.asked.last.last
  end

  test "after the switch from Brain 2, says Brain, and still finds a Safari window from before it" do
    data.join("brain2-switch/0001").tap(&:mkpath).join("journal.json").write(%({"names_at":"x"}))
    browsers = FakeBrowsers.new
    assert_equal 0, open(:macos, browsers:)
    assert_equal [ :installed_app, "http://127.0.0.1:8794", [ "Brain 3", "Brain" ] ], browsers.asked[1]
  end

  test "voids the code when no browser took it, and says where Brain is" do
    assert_equal 1, open(:macos, browsers: FakeBrowsers.new(opens: false))

    assert_not data.join("launch-code").exist?, "a code no browser received stays redeemable"
    assert_equal "Não consegui abrir o navegador; abra http://127.0.0.1:8794 nele.\n", @err.string
  end

  test "hands the WSL2 opener a page only the owner can read, never the link, and deletes both once the browser took the code" do
    runner = FakeLauncherRunner.new { |argv| argv.first == "wslview" }

    assert_equal 0, open(:wsl, runner:, code_wait: 5)

    argv = runner.commands("wslview").sole.argv
    assert_not runner.commands("wslview").sole.output, "a browser wslview starts must not hold brain open's output"
    page = Pathname(argv.last)
    assert_equal [ "wslview", data.join(page.basename).to_s ], argv
    assert_match(/\Alaunch-\h{16}\.html\z/, page.basename.to_s)
    assert_equal 0o600, page.stat.mode & 0o777
    code = data.join("launch-code").read
    assert_includes page.read, %(<meta http-equiv="refresh" content="0;url=http://127.0.0.1:8794/session/new?code=#{code}">)
    assert_includes page.read, %(<meta name="referrer" content="no-referrer">)
    assert_not_includes runner.argv_text, code

    File.delete(data.join("launch-code")) # the app redeemed it (LaunchCode.redeem consumes the file)
    wait_until { !page.exist? }
    assert_not page.exist?, "the page outlived the code"
  end

  # A snap browser (Ubuntu's Firefox and Chromium) reads no hidden folder of the home, so a page in the data folder would
  # never open: the link goes to xdg-open itself, and the code is still the owner's alone and voided when unused.
  test "hands Linux's xdg-open the session link, and voids the code no browser redeemed" do
    runner = FakeLauncherRunner.new { |argv| argv.first == "xdg-open" }

    assert_equal 0, open(:linux, runner:, env: { "DISPLAY" => ":0" }, code_wait: 1)

    code = data.join("launch-code").read
    assert_equal 0o600, data.join("launch-code").stat.mode & 0o777
    assert_equal [ "xdg-open", "http://127.0.0.1:8794/session/new?code=#{code}" ], runner.commands("xdg-open").sole.argv
    assert_not runner.commands("xdg-open").sole.output, "a browser xdg-open starts must not hold brain open's output"
    assert_empty data.glob("launch-*.html")
    assert_not_includes @out.string + @err.string, code
    wait_until { !data.join("launch-code").exist? }
    assert_not data.join("launch-code").exist?
  end

  test "asks no browser for its tabs when told not to, as the installer does, and opens the link instead" do
    browsers = FakeBrowsers.new(focus: :focused)

    assert_equal 0, open(:macos, browsers:, focus: false)
    assert_equal [ :installed_app, :open_url ], browsers.asked.map(&:first)
  end

  test "voids a code and its page that no browser redeemed once the wait is over, but never a newer launch's code" do
    runner = FakeLauncherRunner.new { |argv| argv.first == "wslview" }

    assert_equal 0, open(:wsl, runner:, code_wait: 1)
    assert_equal "wslview", runner.calls.sole.argv.first
    wait_until { data.children.none? { it.basename.to_s.start_with?("launch") } }
    assert_empty data.children.select { it.basename.to_s.start_with?("launch") }

    assert_equal 0, open(:wsl, runner:, code_wait: 1)
    data.join("launch-code").write("a-newer-launch") # another click minted its own code meanwhile
    wait_until { data.glob("launch-*.html").empty? }
    # Once the page is gone the code is settled: void puts a newer code back before it removes the page.
    assert_equal "a-newer-launch", data.join("launch-code").read
  end

  test "says how to get wslview when WSL2 cannot open the Windows browser, and voids the code" do
    assert_equal 1, open(:wsl, runner: FakeLauncherRunner.new)

    assert_includes @err.string, "instale o pacote wslu (ele traz o comando wslview)"
    assert_empty data.children.select { it.basename.to_s.start_with?("launch") }
  end

  test "opens nothing on a Linux with no display" do
    runner = FakeLauncherRunner.new { flunk "it ran an opener with no display" }

    assert_equal 1, open(:linux, runner:)
    assert_empty data.children.select { it.basename.to_s.start_with?("launch") }
  end

  test "names the log and opens nothing when Brain does not answer" do
    browsers = FakeBrowsers.new(focus: :focused)

    assert_equal 1, open(:macos, browsers:, up: false)
    assert_empty browsers.asked
    assert_equal "O Brain 3 não respondeu em http://127.0.0.1:8794. O registro dele está em #{data.join("log/brain.log")}.\n", @err.string
  end

  test "asks the release's update check to run in the background, detached, with the service's environment" do
    current.join("lib/tasks").mkpath
    current.join("lib/tasks/update.rake").write("")
    data.join("service.env").tap { it.write("RAILS_ENV=production\nPORT=8794\n") }.chmod(0o600)
    runner = FakeLauncherRunner.new

    assert_equal 0, open(:macos, runner:, browsers: FakeBrowsers.new(focus: :focused))

    argv, options = runner.spawned.sole
    assert_equal [ RbConfig.ruby, "bin/rails", "brain:update:check" ], argv
    assert_equal({ "RAILS_ENV" => "production", "PORT" => "8794", "HOME" => @home.to_s }, options[:env])
    assert options[:unsetenv_others]
  end

  test "asks for no update check when the release has none, or the installer opens the browser" do
    data.join("service.env").tap { it.write("PORT=8794\n") }.chmod(0o600)
    runner = FakeLauncherRunner.new
    assert_equal 0, open(:macos, runner:, browsers: FakeBrowsers.new(focus: :focused))
    assert_empty runner.spawned

    current.join("lib/tasks").mkpath
    current.join("lib/tasks/update.rake").write("")
    assert_equal 0, open(:macos, runner:, browsers: FakeBrowsers.new(focus: :focused), update_check: false)
    assert_empty runner.spawned
  end

  test "starts nothing while an update runs, says so, and opens Atualização when Brain answers again" do
    job = Brain::Updater::Job.new(data.join("update"))
    job.start({ "version" => "3.0.1" })
    runner = FakeLauncherRunner.new
    browsers = FakeBrowsers.new

    assert_equal 1, open(:macos, runner:, browsers:, up: false)
    assert_empty runner.calls
    assert_empty runner.spawned
    assert_empty browsers.asked
    assert_match "está sendo atualizado agora", @err.string
    assert_match "Clique no ícone de novo", @err.string

    @err.truncate(0)
    # The owner waits at the icon, and the update ends while it waits.
    assert_equal 0, open(:macos, runner:, browsers:, up: true, update_wait: 60, sleeper: ->(_) { job.finish(:succeeded) })
    assert_match "to=update", browsers.asked.flatten.grep(/session\/new/).first.to_s
  end

  test "says in plain words, and names the folders, why Brain stayed closed after an update it could not settle" do
    job = Brain::Updater::Job.new(data.join("update"))
    job.start({ "version" => "3.0.1" })
    job.finish(:failed, reason: :interrupted, rollback: "incomplete", journal: "refused")
    id = job.read["id"]
    runner = FakeLauncherRunner.new { |argv| argv[0] == "launchctl" }

    assert_equal 1, open(:macos, runner:, up: false)

    assert_match "O Brain não abriu porque a última atualização foi interrompida", @err.string
    assert_includes @err.string, data.join("storage").to_s
    assert_includes @err.string, "previous-#{id}, failed-#{id}, backup-#{id}"
    assert_match "nada foi apagado", @err.string
    assert_no_match(/bin\/rails|launchctl|mv |rm /, @err.string, "no command strings on screen (L-07)")
  end

  test "tells each shape renames could not settle in its own words, and the general one for a job that names none (#270)" do
    {
      "no_storage" => "a pasta dos dados não está no lugar",
      "occupied" => "teria de pôr uma pasta onde já existe outra",
      "mismatch" => "a versão instalada não combina com os dados",
      nil => "não deu para desfazê-la sozinha"
    }.each do |shape, words|
      data.join("update/job.json").delete if data.join("update/job.json").exist?
      job = Brain::Updater::Job.new(data.join("update"))
      job.start({ "version" => "3.0.1" })
      job.finish(:failed, reason: :interrupted, rollback: "incomplete", journal: "refused", **({ refused: shape } if shape).to_h)
      @err.truncate(0)
      @err.rewind

      assert_equal 1, open(:macos, runner: FakeLauncherRunner.new { |argv| argv[0] == "launchctl" }, up: false)

      assert_match words, @err.string, shape.inspect
      assert_no_match(/devolver os dados à pasta storage/, @err.string, "no advice that would make a mixed pair by hand")
    end
  end

  test "says an update holds Brain closed while a quiet updater still holds its lock, at once, without waiting it out (#270)" do
    job = Brain::Updater::Job.new(data.join("update"))
    job.start({ "version" => "3.0.1" })
    job.update { it.merge!("updater" => true, "journal" => "staged") }
    stale = JSON.parse(job.path.read).merge("updated_at" => (Time.now - 2 * Brain::Updater::Job::STALE_AFTER).utc.iso8601)
    job.path.write(JSON.generate(stale))
    holder = Brain::Updater::Job.new(data.join("update"))
    holder.hold!
    waited = 0

    assert job.running?, "staleness never overrides the lock"
    assert_equal 1, open(:macos, runner: FakeLauncherRunner.new, up: false, update_wait: 60, sleeper: ->(_) { waited += 1 })

    assert_match "Uma atualização está segurando o Brain fechado", @err.string
    assert_includes @err.string, I18n.t("update.wedged"), "the locale's words"
    assert_equal I18n.t("update.wedged"), Brain::Launcher::Opener::WEDGED, "the stand-in says the same"
    assert_equal 0, waited
    holder.release
    assert_not job.running?, "with the lock gone, the stale job no longer runs"
  ensure
    holder&.release
  end

  test "starts nothing while a restore switches the folders, and says so in its own words" do
    job = Brain::Updater::Restore::Job.new(data.join("restore"))
    job.start({ "version" => "3.0.0" })
    runner = FakeLauncherRunner.new { |argv| argv[0] == "launchctl" }

    assert_equal 1, open(:macos, runner:, up: false, update_wait: 0)
    assert_empty runner.commands("launchctl").select { it.argv[1].in?(%w[ kickstart bootstrap ]) }
    assert_match "está sendo restaurado agora", @err.string
    assert_match "A restauração ainda não terminou", @err.string
    assert_no_match(/atualiza/i, @err.string)

    browsers = FakeBrowsers.new(focus: :focused)
    assert_equal 0, open(:macos, runner:, browsers:, up: true, update_wait: 60, sleeper: ->(_) { job.finish(:succeeded) })
    assert_no_match "to=update", browsers.asked.flatten.join(" ")
  end

  test "says in plain words, and names the folders, why Brain stayed closed after a restore it could not settle" do
    { "no_storage" => "uma das pastas dos dados não está no lugar", "occupied" => "onde já existe outra", "mismatch" => "não são do mesmo Brain", nil => "não deu para desfazê-la sozinha",
      "../x" => "não deu para desfazê-la sozinha" }.each do |shape, words|
      FileUtils.rm_rf(data.join("restore"))
      job = Brain::Updater::Restore::Job.new(data.join("restore"))
      id = job.start({ "version" => "3.0.0" })["id"]
      job.finish(:failed, reason: :interrupted, rollback: "incomplete", journal: "refused", **({ refused: shape } if shape).to_h)
      @err.truncate(0)
      @err.rewind

      assert_equal 1, open(:macos, runner: FakeLauncherRunner.new { |argv| argv[0] == "launchctl" }, up: false)
      assert_match words, @err.string, shape.inspect
      assert_includes @err.string, "#{data.join("restore")} (as pastas kept-#{id}, staging-#{id}, failed-#{id})"
      assert_no_match(/%\{|atualiza|mv |rm /, @err.string)
    end
  end

  test "says a restore holds Brain closed while its quiet program still holds the lock" do
    job = Brain::Updater::Restore::Job.new(data.join("restore"))
    job.start({ "version" => "3.0.0" })
    job.update { it.merge!("updater" => true, "journal" => "staged") }
    job.path.write(JSON.generate(JSON.parse(job.path.read).merge("updated_at" => (Time.now - 2 * Brain::Updater::Job::STALE_AFTER).utc.iso8601)))
    job.hold!

    assert_equal 1, open(:macos, runner: FakeLauncherRunner.new, up: false, update_wait: 60, sleeper: ->(_) { flunk "it waited" })
    assert_includes @err.string, I18n.t("restores.wedged")
    assert_equal I18n.t("restores.wedged"), Brain::Launcher::Opener::RESTORE_WEDGED, "the stand-in says the same"
  ensure
    job&.release
  end

  test "on a Linux desktop the refusal also goes to a notification, since the menu entry shows nothing of stderr" do
    job = Brain::Updater::Job.new(data.join("update"))
    job.start({ "version" => "3.0.1" })
    job.finish(:failed, reason: :interrupted, rollback: "incomplete", journal: "refused")
    runner = FakeLauncherRunner.new { |argv| argv[0] == "notify-send" }

    assert_equal 1, open(:linux, runner:, env: { "DISPLAY" => ":0" }, up: false)

    argv = runner.commands("notify-send").sole.argv
    assert_equal [ "notify-send", "--app-name=Brain 3", "--", "Brain 3" ], argv.first(4)
    assert_match "O Brain não abriu porque a última atualização foi interrompida", argv.last
    assert_equal @err.string.chomp, argv.last
    assert_empty runner.spawned, "no dialog when the notification went"
  end

  test "falls back to zenity without notify-send, and with neither still says it on stderr and fails as before" do
    job = Brain::Updater::Job.new(data.join("update"))
    job.start({ "version" => "3.0.1" })
    job.finish(:failed, reason: :interrupted, rollback: "incomplete", journal: "refused")
    runner = FakeLauncherRunner.new

    assert_equal 1, open(:linux, runner:, env: { "WAYLAND_DISPLAY" => "wayland-0" }, up: false)
    argv, = runner.spawned.sole
    assert_equal [ "zenity", "--error", "--no-markup", "--title=Brain 3" ], argv.first(4)
    assert_equal "--text=#{@err.string.chomp}", argv.last

    @err.truncate(0)
    @err.rewind
    neither = FakeLauncherRunner.new
    neither.define_singleton_method(:spawn_detached) { |*| false }
    assert_equal 1, open(:linux, runner: neither, env: { "DISPLAY" => ":0" }, up: false)
    assert_match "O Brain não abriu porque", @err.string
    assert_equal 1, Brain::Launcher::Runner.new.run("brain3-no-such-notifier-#{SecureRandom.hex(4)}").then { it.ok? ? 0 : 1 }, "a missing tool is a failed result, not an error"
  end

  test "sends no notification on macOS or WSL, where the icon says it itself" do
    runner = FakeLauncherRunner.new

    assert_equal 1, open(:macos, runner:, browsers: FakeBrowsers.new, up: false)
    assert_equal 1, open(:wsl, runner:, env: { "DISPLAY" => ":0" }, up: false)

    assert_empty runner.commands("notify-send")
    assert_empty runner.spawned
  end

  test "opens Atualização at once when Brain already answers during an update, without waiting" do
    job = Brain::Updater::Job.new(data.join("update"))
    job.start({ "version" => "3.0.1" })
    browsers = FakeBrowsers.new

    assert_equal 0, open(:macos, browsers:, up: true, update_wait: 0)

    assert_match "to=update", browsers.asked.flatten.grep(/session\/new/).first.to_s
    assert_empty @err.string
  end

  private
    def data = @home.join(".local/share/brain").tap(&:mkpath).tap { it.join("port").write("8794\n") unless it.join("port").exist? }
    def current = @home.join(".local/share/brain-app/current").tap(&:mkpath)

    def open(os, runner: FakeLauncherRunner.new, browsers: nil, env: {}, up: true, update_check: true, focus: true, code_wait: 120, update_wait: 0, sleeper: ->(_) { })
      host_os, kernel = { macos: [ "darwin24", "" ], linux: [ "linux-gnu", "6.8.0" ], wsl: [ "linux-gnu", "6.6.87-microsoft-standard-WSL2" ] }.fetch(os)
      data
      folders = { "BRAIN_DATA_DIR" => data.to_s, "BRAIN_APP_DIR" => current.dirname.to_s }
      instance = Brain::Launcher::Instance.new(env: folders.merge(env), home: @home, host_os:, kernel_release: kernel)
      service = Brain::Launcher::Service.new(instance, runner:, up: -> { up })
      Brain::Launcher::Opener.new(instance, runner:, service:, browsers:, out: @out, err: @err, update_check:, focus:, up_timeout: 0, code_wait:, update_wait:, sleeper:).call
    end

    def wait_until(seconds: 10)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      sleep 0.1 until yield || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    end
end

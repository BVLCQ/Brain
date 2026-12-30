require "test_helper"
require "json"
require "open3"
require "socket"

# script/evidence/install-wizard, the clean-install jobs' second half (P8-08), from a copy of its own over a home of its
# own. Nothing here installs: `script/install` is a stand-in that ends as the real one does, with the real `bin/brain open`.
class InstallWizardTest < ActiveSupport::TestCase
  RUNNER = Rails.root.join("script/evidence/install-wizard")
  KEY = [ *"0".."9", *"a".."f" ].join * 2
  CODE = "aB3" * 14 + "x"
  ADDRESS = "brain-abcdefghijkl"
  OPENS = %(printf '%%s\\n' "$1" >>'%1$s/pressed'; [ -e '%1$s/deaf' ] || rm -f '%1$s/stopped')

  setup do
    @dir = Pathname(Dir.mktmpdir("install-wizard-"))
    @root, @home, @bin = %w[check home bin].map { @dir.join(it).tap(&:mkpath) }
    @data = @home.join("data")
    @root.join("script/evidence").mkpath
    FileUtils.cp([ RUNNER, RUNNER.dirname.join("leaks") ], @root.join("script/evidence"))
    %w[Library/Logs/Brain .local/state/brain data/log data/tmp].each { @home.join(it).mkpath }
    @data.join("master.key").write("#{KEY}\n")
    # Whatever the launcher might ask of this computer's service manager answers no; the runner's one question, yes.
    program(@bin.join("launchctl"), %([ "$1" = bootout ] && touch '#{@dir}/stopped'; [ "$*" = "print gui/$(id -u)/app.brain3.prova" ] && echo "state = running"))
    program(@bin.join("systemctl"), %([ "$*" = "--user is-active app.brain3.prova.service" ] && echo active))
    # Brain stops by the service manager, or by its pid, and comes back when the system opens its address.
    program(@bin.join("open"), OPENS % @dir)
    program(@bin.join("xdg-open"), OPENS % @dir)
    # A wrong `brain open` mints its code a moment after Brain answers: at the check's second sleep, for one.
    program(@bin.join("sleep"), %([ -e '#{@dir}/minting' ] && [ -e '#{@dir}/pressed' ] && [ ! -e '#{@dir}/stopped' ] && echo >>'#{@dir}/minting' && [ "$(wc -l <'#{@dir}/minting')" -ge 2 ] && touch '#{@data}/launch-code'; exit 0))
    @data.join("start-link").tap(&:mkpath).join("address").write("#{ADDRESS}\n#{@data}")
    say_in_the_install_log "serviço de login: #{RUBY_PLATFORM.include?("darwin") ? "launchd app.brain3.prova" : "nenhum"}"
  end

  teardown do
    @server&.close
    @brain&.join
    Process.kill("KILL", @pid) if @pid && alive?(@pid)
    FileUtils.rm_rf(@dir)
  end

  test "refuses a machine that is not CI's before it does anything" do
    %w[tools libraries run extension logs].each do |command|
      out, err, status = Open3.capture3({ "CI" => nil }, RUNNER.to_s, command)

      assert_not status.success?, command
      assert_equal "", out
      assert_match(/runs in CI alone/, err)
    end
  end

  # CI=true is exported on some developers' computers, where `run` would install over their Brain and `extension` stop it.
  test "refuses a machine that says CI and is not the job's: no release of its own, or no `run` before `extension`" do
    install_that "touch '#{@dir}/installed'"
    [ nil, "", "https://exemplo.test/dist" ].product([ %w[run], %w[unchecked run] ]).each do |release, part|
      out, status = wizard(*part, "BRAIN_RELEASE_URL" => release)

      assert_not status.success?, [ release, part ].inspect
      assert_includes out, "BRAIN_RELEASE_URL is no folder of one"
    end
    assert_not @dir.join("installed").exist?

    install_an_extension_kit
    @root.join("tmp/install-code").delete
    [ %w[extension], %w[unchecked extension] ].each do |part|
      out, status = wizard(*part)
      assert_not status.success?, part.inspect
      assert_includes out, "extension goes after run"
    end
    assert_empty %w[turns asked browsed].select { @dir.join(it).exist? }, "Brain was touched"
    assert_not @root.join("tmp/install-check").exist?
  end

  test "hands the browser the launcher's own link, in a file that is the user's alone, and prints it nowhere" do
    install_that "exec #{RbConfig.ruby} #{Rails.root.join("bin/brain")} open --no-update-check --no-focus"

    out, status = wizard("run")

    assert status.success?, out
    link = @dir.join("seen").read
    assert_match(%r{\Ahttp://127\.0\.0\.1:#{port}/session/new\?code=[A-Za-z0-9]{43}\n\z}, link)
    assert_equal "-rw-------", @dir.join("mode").read.strip
    assert_not_includes out, link[/code=(\w+)/, 1]
    assert_includes @dir.join("argv").read, "test/evidence/install-wizard.json --head http://127.0.0.1:#{port} --link"
  end

  test "is red when the installer opens no browser, changes the key or the port, or leaves the code good" do
    { "exit 0" => "handed the browser no link", "exit 1" => nil,
      %(echo #{"9f" * 16} >"$BRAIN_DATA_DIR/master.key") => "changed the master key",
      %(echo 8799 >"$BRAIN_DATA_DIR/port") => "changed the port" }.each do |ending, message|
      serve
      install_that ending
      out, status = wizard("run")

      assert_not status.success?, ending
      assert_includes out, message.to_s
      assert_not @dir.join("seen").exist?, "the browser opened after: #{ending}"
      @data.join("master.key").write("#{KEY}\n")
    end

    install_that "exec #{RbConfig.ruby} #{Rails.root.join("bin/brain")} open --no-update-check --no-focus", redeems: false
    out, status = wizard("run")
    assert_not status.success?
    assert_includes out, "the one-time code is still good"
  end

  test "stops Brain and calls the window's address, which must start it, open nothing and mint nothing" do
    install_that "exec #{RbConfig.ruby} #{Rails.root.join("bin/brain")} open --no-update-check --no-focus"
    out, status = wizard("run")
    assert status.success?, out
    assert_includes out, "The window's address starts a stopped Brain"
    assert_equal [ "#{ADDRESS}:--help?ignored" ], @dir.join("pressed").readlines(chomp: true)

    { -> { @dir.join("minting").write("") } => "the address minted a sign-in code", -> { @dir.join("deaf").write("") } => "the address did not start Brain", -> { @page = "<a href=\"brain-x:\">" } => "does not offer its address",
      -> { @data.join("start-link/address").delete } => "registered no address" }.each do |breakage, message|
      breakage.call
      FileUtils.rm_f([ @dir.join("stopped"), @dir.join("pressed") ])
      serve
      out, status = wizard("run")
      assert_not status.success?, message
      assert_includes out, message
    end
  end

  test "is red when Brain is not the running login service of a Mac or of WSL2" do
    { "Darwin" => [ "launchd", "app.brain3.prova", "launchctl" ], "Linux" => [ "systemd", "app.brain3.prova.service", "systemctl" ] }.each do |system, (manager, service, tool)|
      program(@bin.join("uname"), %([ "$1" = -r ] && echo 6.6-microsoft-standard-WSL2 || echo #{system}))
      install_that "exit 0"

      say_in_the_install_log "serviço de login: nenhum; Brain iniciado sem serviço"
      out, status = wizard("run")
      assert_not status.success?
      assert_includes out, "the installer registered no login service with #{manager}"

      say_in_the_install_log "serviço de login: #{manager} #{service}"
      assert_includes wizard("run").first, "Brain runs as the login service: #{manager} #{service}"

      program(@bin.join(tool), "echo failed; exit 3")
      out, status = wizard("run")
      assert_not status.success?
      assert_includes out, "#{manager} does not run #{service}"
    end
  end

  # `extension` over a stand-in of the installed command, which has the four it is asked for, and of the browser, which says in the
  # database what a press would: what is judged is that each broken step is red, by its own message.
  test "takes an extension from the installed command to its records, before and after Brain starts again" do
    install_an_extension_kit
    out, status = wizard("extension")

    assert status.success?, out
    assert_equal %w[install-extension-preview install-extension install-extension-restarted], @dir.join("browsed").readlines(chomp: true)
    assert_equal [ "new forno_demo", "validate #{package}", "validate broken/forno_demo", "preview #{package}" ], @dir.join("asked").readlines(chomp: true)
    assert_equal "", @dir.join("kit-environment").read, "nothing of this shell's reaches the kit"
    assert_predicate @dir.join("ended"), :exist?, "the preview was told to end"
    assert_equal %w[running stopped], @dir.join("turns").readlines(chomp: true), "Brain was stopped between the two walks"
    assert_operator @dir.join("listings").readlines.size, :>, 2, "it waited for the program that Brain itself had started"
    assert_match(/Not compared, since an idle Brain writes them: the tables .*\bevents\b.*\bruns\b.*, and log\/\* .*update\/\*/, out)
    assert_includes out, "both records stayed"
    assert_not_includes out, CODE
  end

  test "starts a Brain that went to sleep before the extension's step" do
    install_an_extension_kit
    @dir.join("stopped").write("")
    out, status = wizard("extension")

    assert status.success?, out
    assert_equal %w[stopped running stopped], @dir.join("turns").readlines(chomp: true)
  end

  test "is red, by a message of its own, at each step of an extension that goes wrong" do
    { "new" => "new made no package", "validate-sound" => "validate refused the package that new made", "validate-broken" => "validate ended with 0, and not 4",
      "validate-code" => "validate ended with 1, and not 4", "validate-silent" => "does not name the file that is wrong", "validate-other" => "does not name the file that is wrong",
      "preview-dead" => "the preview did not open", "preview-mute" => "the preview did not open", "preview-left" => "the preview left behind: ",
      "preview-wrote" => "the preview changed the installed Brain: extension_records", "preview-task" => "the preview changed the installed Brain: tasks",
      "preview-file" => "the preview changed the installed Brain: ./extensions/forno_demo", "preview-red" => "the preview did not end well", "preview-deaf" => "the preview did not end in a minute",
      "preview-answers" => "the preview's Brain still answers", "preview-runs" => "a process of the preview is still running: 4242 solid-queue-worker(1)",
      "browser-install-extension-preview" => "the preview's page did not do", "preview-stuck" => "the preview's page did not do",
      "browser-install-extension" => "the pages did not take the extension in", "browser-install-extension-restarted" => "the pages did not go on with the extension",
      "forgets-1" => "does not keep the 1 record", "forgets-2" => "does not keep the 2 record", "exports-1" => "exported no record FORNO-0001", "exports-2" => "exported no record FORNO-0002",
      "open" => "brain3 open handed the browser no link" }.each do |fault, message|
      install_an_extension_kit(fault)
      out, status = wizard("extension")

      assert_not status.success?, fault
      assert_includes out, message, fault
      assert_not_includes out, "both records stayed", fault
      assert_not @dir.join("outlived").exist?, "#{fault}: it waited for as long as the preview liked"
    end
  end

  test "says nothing of a run whose own words hold the code or the key" do
    install_that "echo 'a chave: #{KEY}'; exit 0"
    out, status = wizard("run")

    assert_not status.success?
    assert_not_includes out, KEY
    assert_match(/nothing is kept: .*run\.log/, out)
    assert_empty @root.glob("tmp/install-check/**/*")
  end

  test "looks for the code the browser used, and forgets it afterwards" do
    install_that "exec #{RbConfig.ruby} #{Rails.root.join("bin/brain")} open --no-update-check --no-focus"
    assert wizard("run").last.success?
    code = @root.join("tmp/install-code").read.strip
    assert_equal @dir.join("seen").read[/code=(\w+)/, 1], code
    assert_equal 0o600, @root.join("tmp/install-code").stat.mode & 0o777

    @data.join("log/brain.log").write("x #{code[0, 20]}\n  #{code[20..]} y\n")
    out, status = wizard("logs")
    assert_not status.success?, "half of it on each line"
    assert_match(/nothing is kept: .*brain\.log/, out)

    @data.join("log/brain.log").write("nada\n")
    assert wizard("logs").last.success?
    assert_not @root.join("tmp/install-code").exist?
  end

  test "keeps nothing of the logs when a sign-in code or the instance's key is in them" do
    code = CODE
    { "Started GET \"/session/new?code=#{code}\"" => false, "opened #{code} for him" => false, "the key is #{KEY}" => false,
      "Started GET \"/session/new?code=[FILTERED]\" commit=#{"a1" * 20} sha256=#{"b2" * 32}" => true }.each do |line, kept|
      %w[Library/Logs/Brain .local/state/brain].each { @home.join(it, "install-1.log").write("instalado\n") }
      @data.join("log/brain.log").write("#{line}\n")
      out, status = wizard("logs")

      assert_equal kept, status.success?, "#{line}: #{out}"
      assert_equal (kept ? %w[brain.log install-0.log install-1.log] : []), @root.glob("tmp/**/*").select(&:file?).map { it.basename.to_s }.sort, line
      assert_equal kept, out.include?(line), line
      assert_not_includes out, code
      assert_not_includes out, KEY
    end
  end

  test "finds a secret however it is written, and nothing in what a clean run says" do
    keys = %w[key code].zip([ KEY, CODE ]).map { |name, secret| @dir.join(name).tap { it.write("#{secret}\n") } }
    session = "#{"Zm9y" * 30}--#{"Zm9y" * 4}--#{"Zm9y" * 5}Zg=="
    said = @dir.join("said.log")

    { "percent" => "to=/session/new%3Fcode%3D#{CODE}", "percent, twice" => "%253Fcode%253D#{CODE}", "json" => "new?code\\u003d#{CODE}", "colour" => "code=\e[32m#{CODE}\e[0m",
      "colour inside" => CODE.dup.insert(9, "\e[1m"), "json colour" => CODE.dup.insert(9, "\\u001b[1m"), "upper case" => CODE.upcase, "key, upper case" => KEY.upcase,
      "wrapped" => CODE.scan(/.{1,16}/).join("\n"), "key, wrapped" => KEY.scan(/.{1,16}/).join("\r\n    "), "base64" => Base64.strict_encode64("code #{CODE} fim"),
      "base64, wrapped" => Base64.encode64("https://exemplo.test/?a=1&c=#{CODE}"), "key, base64" => Base64.strict_encode64("a#{KEY}"), "key's bytes" => Base64.urlsafe_encode64([ KEY ].pack("H*")),
      "cookie" => "Set-Cookie: _brain_session=#{CGI.escape(session)}; path=/", "cookie in json" => %({"name":"_brain_session","value":"#{session}"}), "cookie, no name" => session
    }.each do |form, text|
      said.binwrite("antes\n#{text}\ndepois\n")
      out, status = Open3.capture2e(RUNNER.dirname.join("leaks").to_s, *keys.map(&:to_s), "--", said.to_s)

      assert_equal [ 3, "#{said}\n" ], [ status.exitstatus, out ], form
    end

    said.write(<<~LOG)
      Started GET "/session/new?code=[FILTERED]" and code=[one-time code]
      {"channel":"Turbo::StreamsChannel","signed_stream_name":"Im93bmVyX3BhZ2VzIg==--#{"4f" * 32}"}
      commit=#{"a1" * 20} sha256=#{"b2" * 32} integrity=sha256-#{"Zm9y" * 10}Zm8=
      a sessão fica em _brain_session, 100% local
    LOG
    assert_equal [ "", 0 ], Open3.capture2e(RUNNER.dirname.join("leaks").to_s, *keys.map(&:to_s), "--", said.to_s).then { |out, status| [ out, status.exitstatus ] }
    assert_not_includes [ 0, 3 ], Open3.capture2e(RUNNER.dirname.join("leaks").to_s, "--", @dir.join("nowhere").to_s).last.exitstatus, "what cannot be read is not clean"
  end

  private
    def say_in_the_install_log(line)
      %w[Library/Logs/Brain .local/state/brain].each { @home.join(it, "install-0.log").write("#{line}\n") }
    end

    def wizard(*command, **more)
      env = { "CI" => "true", "BRAIN_RELEASE_URL" => "file://#{@dir}/dist", "HOME" => @home.to_s, "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_APP_DIR" => @dir.join("app").to_s,
              "XDG_STATE_HOME" => nil, "BRAIN_OPEN_CODE_WAIT" => "20", "PATH" => "#{@bin}:/usr/bin:/bin:/usr/sbin:/sbin", **more }
      Open3.capture2e(env, @root.join("script/evidence/install-wizard").to_s, *command)
    end

    # The installer ends with `ending`. The browser keeps what it was given, and uses the code up unless told otherwise.
    def install_that(ending, redeems: true)
      serve
      @root.join("script/install").write("#{ending}\n")
      program(@root.join("script/evidence/capture"), <<~SH)
        printf '%s\\n' "$*" >'#{@dir}/argv'
        while [ $# -gt 0 ]; do [ "$1" = --link ] && link=$2; shift; done
        cat "$link" >'#{@dir}/seen'
        ls -l "$link" | cut -c1-10 >'#{@dir}/mode'
        #{%(rm -f '#{@data}/launch-code') if redeems}
        exit 0
      SH
    end

    def package = @dir.join("forno-demo/forno_demo")

    # The installed command and the browser, with one `fault` or none. The database is one of two tables, read by the script with the library that
    # the command's own line leads to.
    def install_an_extension_kit(fault = nil)
      serve
      FileUtils.rm_rf([ package.dirname, @data.join("extensions"), @data.join("exports"), *%w[browsed asked kit-environment ended stopped pressed turns listings outlived naps].map { @dir.join(it) } ])
      @root.join("tmp").tap(&:mkpath).join("install-code").write("#{CODE}\n") # `run` was here
      @root.join("test/evidence").tap(&:mkpath).join("install-extension.json").write(%(    {"fill": "#extension-source", "value": "#{package}"},\n))
      database = @data.join("storage").tap(&:mkpath).join("production.sqlite3").tap { FileUtils.rm_f(it) }
      sql(database, "CREATE TABLE extension_records (code TEXT)", "CREATE TABLE tasks (title TEXT)")
      library = @dir.join("release/vendor/bundle/ruby/4.0.0/gems/sqlite3-1").tap(&:mkpath).join("lib")
      library.make_symlink(sqlite_library) unless library.symlink?

      @home.join(".local/bin").mkpath
      # Ruby, as the real one: a shell cannot trap an interrupt that the shell which put it in the background had it ignore.
      @dir.join("preview.rb").write(<<~RUBY)
        # What a wait with no bound of its own would see in the end: after more turns than the script's three hundred, however slow this computer
        # is now; or after five minutes, for a wait that takes no turns.
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        later = -> {
          sleep 0.1 until File.size?("#{@dir}/naps").to_i > 400 || (#{fault != "preview-mute"} && Process.clock_gettime(Process::CLOCK_MONOTONIC) - started > 300)
          File.write("#{@dir}/outlived", "")
        }
        %w[INT TERM].each { |signal| trap(signal) { File.write("#{@dir}/ended", ""); exit!(#{fault == "preview-red" ? 1 : 0}) } } unless #{fault.in?(%w[preview-deaf preview-stuck])}
        %w[INT TERM].each { |signal| trap(signal, "IGNORE") } if #{fault.in?(%w[preview-deaf preview-stuck])}
        later.call if #{fault == "preview-mute"}
        $stdout.puts '{"ok":true,"data":{"link":"http://127.0.0.1:#{fault == "preview-answers" ? port : 1}/session/new?code=#{CODE}","page":"/forno_demo"}}'
        $stdout.flush
        later.call
      RUBY
      program(@home.join(".local/bin/brain3"), <<~SH)
        fault='#{fault}'
        if [ "$1" = open ]; then
          if curl -fsS -o /dev/null --max-time 5 'http://127.0.0.1:#{port}/up' 2>/dev/null; then echo running; else echo stopped; fi >>'#{@dir}/turns'
          rm -f '#{@dir}/stopped'; touch '#{@dir}/pressed'
          [ "$fault" = open ] && exit 0
          #{open_the_link}
          exit 0
        fi
        shift
        [ "$1" = new ] && env | cut -d= -f1 | grep -E '^(CI|BRAIN_.*)$' >'#{@dir}/kit-environment'
        printf '%s\\n' "$*" >>'#{@dir}/asked'
        case "$1:$2" in
          new:*)
            [ "$fault" = new ] && exit 1
            mkdir "$2" && echo '  texts: [dia]' >"$2/screens.yml" ;;
          validate:broken/*)
            [ "$fault" = validate-broken ] && exit 0
            [ "$fault" = validate-other ] && echo 'O arquivo “manifest.yml” está errado.' >&2 && exit 4
            [ "$fault" = validate-silent ] || echo 'O arquivo “screens.yml” está errado.' >&2
            [ "$fault" = validate-code ] && exit 1
            grep -q 'texts: \[dia\]' "$2/screens.yml" || exit 4 ;;
          validate:*) [ "$fault" != validate-sound ] || exit 4 ;;
          preview:*)
            [ "$fault" = preview-dead ] && exit 1
            echo x >'#{@data}/memory-runtime.0123456789abcdef' # Brain's own, on its way to memory-runtime.json
            [ "$fault" = preview-left ] && mkdir "$TMPDIR/brain-demo-1"
            [ "$fault" = preview-file ] && mkdir -p '#{@data}/extensions' && echo x >'#{@data}/extensions/forno_demo'
            [ "$fault" = preview-wrote ] && #{insert(database)}
            [ "$fault" = preview-task ] && #{insert(database, "tasks")}
            exec '#{RbConfig.ruby}' '#{@dir}/preview.rb' ;;
        esac
        exit 0
        exec '#{RbConfig.ruby}' '#{@dir}/release/bin/brain' "$@"
      SH
      # Three hundred turns of a wait are a few seconds when nothing is to come of them.
      program(@bin.join("sleep"), fault.in?(%w[preview-mute preview-deaf preview-stuck]) ? "printf . >>'#{@dir}/naps'" : "exec /bin/sleep 0.05")
      # The user's processes: the installed Brain's; once the preview ended, a program that Brain runs for a moment, and what a demo left, by the name it gives itself.
      program(@bin.join("ps"), <<~SH)
        echo x >>'#{@dir}/listings'
        echo '  311 puma 8.2.0 (tcp://127.0.0.1:1) [brain-3.0.0]'
        [ -e '#{@dir}/ended' ] || exit 0
        [ "$(wc -l <'#{@dir}/listings')" -gt 3 ] || echo ' 4141 /usr/bin/ruby bin/brain-reads-something'
        echo ' 4343 [ruby] <defunct>'
        [ '#{fault}' != preview-runs ] || echo ' 4242 solid-queue-worker(1): waiting for jobs'
      SH
      program(@root.join("script/evidence/capture"), <<~SH)
        name=$(basename "$1" .json)
        echo "$name" >>'#{@dir}/browsed'
        case "$name:#{fault}" in
          "${name}:browser-$name" | install-extension-preview:preview-stuck) exit 1 ;;
          install-extension:forgets-1 | install-extension-restarted:forgets-2 | install-extension-preview:*) exit 0 ;;
        esac
        case "$name" in install-extension) number=1 ;; *) number=2 ;; esac
        [ '#{fault}' = "exports-$number" ] || { mkdir -p '#{@data}/exports' && echo "FORNO-000$number" >'#{@data}/exports/brain-records-forno_demo.html'; }
        #{insert(database)}
      SH
    end

    # What `brain3 open` does with the link: this system's opener is given it.
    def open_the_link
      link = "http://127.0.0.1:#{port}/session/new?code=#{CODE}"
      RUBY_PLATFORM.include?("darwin") ? %(echo 'sharedWorkspace.openURL($.NSURL.URLWithString("#{link}"))' | osascript -) : "xdg-open '#{link}'"
    end

    def insert(database, table = "extension_records") = "'#{RbConfig.ruby}' -I'#{sqlite_library}' -rsqlite3 -e 'SQLite3::Database.new(ARGV[0]).execute(%q(INSERT INTO #{table} VALUES (1)))' '#{database}'"
    def sqlite_library = Pathname(Gem.loaded_specs.fetch("sqlite3").full_gem_path).join("lib")
    def sql(database, *statements) = SQLite3::Database.new(database.to_s).tap { |db| statements.each { db.execute(it) } }.close

    # A Brain that answers any page with the link to its address, on the port the installer recorded, until it is stopped, which
    # `stopped` says: the service manager's stand-in writes it, or the process whose pid it left, when it is told to end.
    def serve
      @page ||= %(<a href="#{ADDRESS}:">)
      @pid ||= spawn(RbConfig.ruby, "--disable-gems", "-e", <<~RUBY, @dir.to_s, @data.join("tmp/server.pid").to_s).tap { Process.detach(it) }
        trap("TERM") { File.write(File.join(ARGV[0], "stopped"), "") }
        File.write(ARGV[1], Process.pid.to_s)
        sleep 1 while File.exist?(ARGV[1])
      RUBY
      sleep 0.02 until @data.join("tmp/server.pid").size?
      @server ||= TCPServer.new("127.0.0.1", 0)
      @brain ||= Thread.new do
        loop do
          client = @server.accept
          client.gets
          client.write("HTTP/1.1 200 OK\r\nContent-Length: #{@page.bytesize}\r\nConnection: close\r\n\r\n#{@page}") unless @dir.join("stopped").exist?
          client.close
        end
      rescue IOError, SystemCallError
        nil
      end
      @data.join("port").write("#{port}\n")
    end

    def alive?(pid)
      Process.kill(0, pid) && true
    rescue Errno::ESRCH
      false
    end

    def port = @server.addr[1]

    def program(path, body)
      path.write("#!/bin/sh\n#{body}\n")
      path.chmod(0o755)
    end
end

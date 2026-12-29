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
    %w[tools libraries run logs].each do |command|
      out, err, status = Open3.capture3({ "CI" => nil }, RUNNER.to_s, command)

      assert_not status.success?, command
      assert_equal "", out
      assert_match(/runs in CI alone/, err)
    end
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

    def wizard(command)
      env = { "CI" => "true", "HOME" => @home.to_s, "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_APP_DIR" => @dir.join("app").to_s,
              "XDG_STATE_HOME" => nil, "BRAIN_OPEN_CODE_WAIT" => "20", "PATH" => "#{@bin}:/usr/bin:/bin:/usr/sbin:/sbin" }
      Open3.capture2e(env, @root.join("script/evidence/install-wizard").to_s, command)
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

    # A Brain that answers any page with the link to its address, on the port the installer recorded, until it is stopped: by
    # the service manager's stand-in, or by its pid, which is a process of its own here.
    def serve
      @page ||= %(<a href="#{ADDRESS}:">)
      @pid = spawn("/bin/sleep", "60").tap { Process.detach(it) } unless @pid && alive?(@pid) # On Linux the last check killed it.
      @data.join("tmp/server.pid").write(@pid.to_s)
      @server ||= TCPServer.new("127.0.0.1", 0)
      @brain ||= Thread.new do
        loop do
          client = @server.accept
          client.gets
          client.write("HTTP/1.1 200 OK\r\nContent-Length: #{@page.bytesize}\r\nConnection: close\r\n\r\n#{@page}") unless stopped?
          client.close
        end
      rescue IOError, SystemCallError
        nil
      end
      @data.join("port").write("#{port}\n")
    end

    # On Linux the check kills the pid; the address' stand-in leaves `pressed`, and Brain is back from then on.
    def stopped?
      return true if @dir.join("stopped").exist?

      !RUBY_PLATFORM.include?("darwin") && !alive?(@pid) && (@dir.join("deaf").exist? || !@dir.join("pressed").exist?)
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

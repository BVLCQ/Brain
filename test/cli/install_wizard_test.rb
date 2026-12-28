require "test_helper"
require "json"
require "open3"
require "socket"

# script/evidence/install-wizard, the clean-install jobs' second half (P8-08), from a copy of its own over a home of its
# own. Nothing here installs: `script/install` is a stand-in that ends as the real one does, with the real `bin/brain open`.
class InstallWizardTest < ActiveSupport::TestCase
  RUNNER = Rails.root.join("script/evidence/install-wizard")
  KEY = [ *"0".."9", *"a".."f" ].join * 2

  setup do
    @dir = Pathname(Dir.mktmpdir("install-wizard-"))
    @root, @home, @bin = %w[check home bin].map { @dir.join(it).tap(&:mkpath) }
    @data = @home.join("data")
    @root.join("script/evidence").mkpath
    FileUtils.cp(RUNNER, @root.join("script/evidence"))
    %w[Library/Logs/Brain .local/state/brain data/log data/tmp].each { @home.join(it).mkpath }
    @data.join("master.key").write("#{KEY}\n")
    # Whatever the launcher might ask of this computer's service manager answers no.
    %w[launchctl systemctl].each { program(@bin.join(it), "exit 1") }
  end

  teardown do
    @server&.close
    @brain&.join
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
      %(echo outra >"$BRAIN_DATA_DIR/master.key") => "changed the master key",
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

  test "keeps nothing of the logs when a sign-in code or the instance's key is in them" do
    code = "aB3" * 14 + "x"
    { "Started GET \"/session/new?code=#{code}\"" => false, "opened #{code} for him" => false, "the key is #{KEY}" => false,
      "Started GET \"/session/new?code=[FILTERED]\" commit=#{"a1" * 20} sha256=#{"b2" * 32}" => true }.each do |line, kept|
      %w[Library/Logs/Brain .local/state/brain].each { @home.join(it, "install-1.log").write("instalado\n") }
      @data.join("log/brain.log").write("#{line}\n")
      out, status = wizard("logs")

      assert_equal kept, status.success?, "#{line}: #{out}"
      assert_equal (kept ? %w[brain.log install-1.log] : []), @root.glob("tmp/**/*").select(&:file?).map { it.basename.to_s }.sort, line
      assert_equal kept, out.include?(line), line
      assert_not_includes out, code
      assert_not_includes out, KEY
    end
  end

  private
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

    # A Brain that answers /up and nothing else, on the port the installer recorded.
    def serve
      @server ||= TCPServer.new("127.0.0.1", 0)
      @brain ||= Thread.new do
        loop do
          client = @server.accept
          client.gets
          client.write("HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
          client.close
        end
      rescue IOError, SystemCallError
        nil
      end
      @data.join("port").write("#{port}\n")
    end

    def port = @server.addr[1]

    def program(path, body)
      path.write("#!/bin/sh\n#{body}\n")
      path.chmod(0o755)
    end
end

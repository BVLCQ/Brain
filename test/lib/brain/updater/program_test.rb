require "test_helper"
require "socket"

# bin/brain-updater itself, from the press to the end, with a release whose files that start Brain are of years from now (spec/08 §5). The
# service manager is a stand-in first on its PATH that keeps what is loaded and the file as it was when it was read, and /up is this test's.
class Brain::Updater::ProgramTest < ActiveSupport::TestCase
  MANAGER = <<~'SH'
    #!/bin/sh
    # What launchctl and systemctl answer, with each change written down, and the file each one reads.
    [ "$1" = --user ] && shift
    case "$1" in
      print) case "$2" in */*/*) [ -f "$ASKED.loaded" ] ;; esac; exit ;;
      print-disabled | show-environment) exit 0 ;;
      is-enabled) echo enabled; exit 0 ;;
      bootout) rm -f "$ASKED.loaded" ;;
      bootstrap | daemon-reload) cat "$SERVICE" >"$ASKED.read"; : >"$ASKED.loaded" ;;
    esac
    echo "$1" >>"$ASKED"
  SH

  setup do
    @up = TCPServer.new("127.0.0.1", 0)
    @rig = ServiceFilesRig.new(RUBY_PLATFORM.include?("darwin") ? "macos" : "linux")
    @asked = @rig.installation.root.join("asked")
    FileUtils.touch("#{@asked}.loaded")
    # The release is this checkout's code, for its bundle to copy the databases, with a program and a bin/rails of its own.
    FileUtils.rm_rf(@rig.release.join("lib"))
    %w[ lib Gemfile Gemfile.lock .ruby-version vendor ].each { File.symlink(Rails.root.join(it), @rig.release.join(it)) if Rails.root.join(it).exist? }
    @rig.release.join("bin/rails").write("exit 0\n")
    # Its gems are its own and its .bundle/config says where, as in a release: the updater hands on nothing that would find them (GEM_HOME, BUNDLE_PATH).
    @rig.release.join("gems", Bundler.ruby_scope).tap { it.dirname.mkpath }.make_symlink(Bundler.bundle_path)
    @rig.release.join(".bundle").tap(&:mkpath).join("config").write(%(---\nBUNDLE_PATH: "gems"\n))
    @rig.job.update { it["plan"]["version"] = Brain::Constants::VERSION }
    @rig.instance.service_env_path.write(@rig.before["environment"].sub("PORT=8791", "PORT=#{@up.addr[1]}"))
    @rig.service_path.write(@rig.before["service"].sub("8791", @up.addr[1].to_s))
    @rig.installation.data_dir.join("port").write("#{@up.addr[1]}\n")
    @before = @rig.texts
    @answering = Thread.new { loop { @up.accept.then { |client| answer(client) } } }
  end

  teardown do
    @answering&.kill&.join
    @up&.close
    @rig&.remove
  end

  test "loads the service again from the file of the version it brought" do
    update

    job = @rig.job.read
    assert_equal "succeeded", job["status"], log
    assert_match(/Nice/, @rig.texts["service"])
    assert_match(/BRAIN_NOVO=1/, @rig.texts["environment"])
    assert_equal @rig.texts["service"], Pathname("#{@asked}.read").binread, "the service manager read the new file"
    assert_equal @rig.system == "macos" ? %w[ bootout enable bootstrap ] : %w[ stop daemon-reload restart ], @asked.readlines(chomp: true)
  end

  test "loads it again from the old file when the new version is not sound" do
    @rig.release.join("bin/rails").write("exit(ARGV.first == 'db:prepare' ? 0 : 1)\n")
    update

    assert_equal [ "rolled_back", "health" ], @rig.job.read.values_at("status", "reason"), log
    assert_equal @before, @rig.texts
    assert_equal @before["service"], Pathname("#{@asked}.read").binread
  end

  private
    def answer(client)
      while (line = client.gets) && line != "\r\n" do end
      client.write("HTTP/1.1 200 OK\r\nX-Brain-Version: #{Brain::Constants::VERSION}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
      client.close
    rescue SystemCallError
      nil
    end

    def log = @rig.installation.data_dir.join("update/update.log").then { it.exist? ? it.read : "no log" }

    # With no port recorded the program would ask the default one, where the Brain installed on this computer may be.
    def update
      assert_equal @up.addr[1], @rig.instance.port
      stubs = @rig.installation.root.join("stubs").tap(&:mkpath)
      %w[ launchctl systemctl ].each { |tool| stubs.join(tool).tap { it.write(MANAGER) }.chmod(0o755) }
      env = { "BRAIN_DATA_DIR" => @rig.installation.data_dir.to_s, "BRAIN_APP_DIR" => @rig.installation.app_dir.to_s, "HOME" => @rig.instance.home.to_s,
        "PATH" => "#{stubs}:#{ENV.fetch("PATH")}", "ASKED" => @asked.to_s, "SERVICE" => @rig.service_path.to_s, "GEM_HOME" => Gem.dir, "GEM_PATH" => Gem.path.join(":") }
      Open3.capture2e(env, RbConfig.ruby, Rails.root.join("bin/brain-updater").to_s, unsetenv_others: true)
    end
end

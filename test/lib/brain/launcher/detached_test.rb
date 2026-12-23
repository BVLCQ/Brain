require "test_helper"

# A program that outlives the request, or the server, that started it carries nothing of the server's but what it is given.
# Puma clears close-on-exec on its listening port so a restart in place keeps it, and every program started after one had that
# port until it ended: the Brain it then started had nowhere to listen (PR #127).
class Brain::Launcher::DetachedTest < ActiveSupport::TestCase
  setup do
    @folder = Pathname(Dir.mktmpdir("brain-detached-"))
    @port = TCPServer.new("127.0.0.1", 0)
    @port.close_on_exec = false
  end

  teardown do
    @port.close unless @port.closed?
    FileUtils.rm_rf(@folder)
  end

  STARTS = {
    "the update's, the restore's and the uninstall's" => ->(argv) { Uninstall.spawner.call(argv, env: { "PATH" => ENV.fetch("PATH") }) },
    "Brain's own server" => ->(argv) { Brain::Launcher::Runner.new.spawn_detached(*argv) },
    "the system's file manager" => ->(argv) { Original::InFolder.launcher.call(argv) },
    "a tool that may leave a program running" => ->(argv) { Thread.new { Brain::Launcher::Runner.new.run(*argv) } }
  }.freeze

  test "the server's port is free again once the server is gone, whatever it started" do
    assert_same Uninstall.spawner, Update::Apply.spawner
    number = @port.addr[1]
    STARTS.each_with_index do |(what, start), at|
      says = @folder.join("child-#{at}")
      start.call([ RbConfig.ruby, "-e", "File.write(ARGV[0] + '.part', $$); File.rename(ARGV[0] + '.part', ARGV[0]); sleep 0.05 while File.exist?(ARGV[0])", says.to_s ])
      Timeout.timeout(20) { sleep 0.05 until says.exist? }

      assert Process.kill(0, says.read.to_i), what
      @port.close
      @port = begin
        TCPServer.new("127.0.0.1", number)
      rescue Errno::EADDRINUSE
        flunk "#{what}: what it started still has the port"
      end
      @port.close_on_exec = false
    ensure
      says.delete if says.exist?
    end
  end
end

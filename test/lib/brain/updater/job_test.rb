require "test_helper"

# The update's job as the icon, the launcher and the next start judge it (spec/08 §5). Before the updater adopts it, the
# app that started it is its process: its pid, on the same boot, and not a zombie (#286). Where nothing reaps a dead Puma
# (a container with no init) it stays a zombie, which kill(0) still answers for, though it holds no file, lock or port.
# Here the test process is that parent: it spawns the "Puma" and does not reap it until the end. The process state comes
# from the real system (/proc, or the real ps).
class Brain::Updater::JobTest < ActiveSupport::TestCase
  setup { @dir = Pathname(Dir.mktmpdir("brain-job-")) }
  teardown { FileUtils.rm_rf(@dir) }

  test "a job whose Puma exited and waits as a zombie for a parent that never reaps it no longer runs" do
    puma = Process.spawn("sleep", "30")
    job = Brain::Updater::Job.new(@dir)
    job.start({ "version" => "3.0.1" })
    job.update { it["pid"] = puma }
    assert job.running?, "its Puma lives"

    Process.kill("TERM", puma)
    wait_until_zombie(puma)

    assert_not job.running?, "a zombie Puma left the job running"
    assert job.abandoned?
  ensure
    if puma
      Process.kill("KILL", puma) rescue Errno::ESRCH
      Process.wait(puma) rescue Errno::ECHILD
    end
  end

  private
    # Bounded well above the few milliseconds a TERMed sleep takes to exit, even on a loaded machine; it returns as soon
    # as the state reads Z.
    def wait_until_zombie(pid)
      600.times do
        return if Brain::Updater::Liveness.zombie?(pid)

        sleep 0.05
      end
      flunk "the process never became a zombie"
    end
end

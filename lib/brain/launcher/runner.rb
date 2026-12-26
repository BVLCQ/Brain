# frozen_string_literal: true

module Brain
  module Launcher
    # Runs the system's tools for the launcher (launchctl, systemctl, osascript, pgrep, xdg-open, wslview, powershell.exe),
    # always as an argument list, never through a shell. Whatever must stay out of every process list (the one-time code)
    # goes on stdin. None gets a descriptor of whoever runs it, the server's port least of all. Tests hand the launcher a fake with the same two methods, as Brain 2's tests faked subprocess.run.
    #
    # The throwaway demo (spec/08 §4) runs none of them, as if this computer had none: a service it reached would be the owner's.
    # `df` alone runs there too, which only reads how full a disk is.
    class Runner
      Result = Data.define(:ok, :out, :code) do
        def self.failed = new(ok: false, out: "", code: nil)

        def ok? = ok
      end

      # Waits for the tool, at most `timeout` seconds in all; a tool that is missing, fails or hangs is a failed result.
      # A program the tool leaves running (a browser xdg-open started) inherits its stdout, and the read would last as
      # long as that program does, so the read has the same deadline: a tool that exited is judged by its status, with
      # whatever it wrote by then. A tool whose output nobody reads (an opener) gets `output: false`: its output and
      # errors go to /dev/null, so the browser it starts holds neither this read nor the launcher's caller's.
      def run(*argv, stdin: nil, env: {}, timeout: 10, output: true, chdir: nil, unsetenv_others: false)
        return Result.failed if demo? && argv.first != "df"

        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
        feed, input = IO.pipe
        reading, writing = output ? IO.pipe : [ nil, File::NULL ]
        begin
          options = { in: feed, out: writing, unsetenv_others: }
          options[:chdir] = chdir.to_s if chdir
          pid = Process.spawn(env, *argv.map(&:to_s), close_others: true, **options, **(output ? {} : { err: File::NULL }))
        ensure
          feed.close
          writing.close if reading
        end
        waiter = Process.detach(pid)
        reader = reading && Thread.new { reading.read }.tap { it.report_on_exception = false }
        give(input, stdin)

        if waiter.join(left(deadline))
          out = reader&.join(left(deadline)) ? reader.value.to_s : ""
          Result.new(ok: waiter.value.success?, out:, code: waiter.value.exitstatus)
        else
          Process.kill("KILL", pid)
          Result.failed
        end
      rescue SystemCallError, IOError
        Result.failed
      ensure
        reader&.kill
        [ input, reading ].compact.each { it.close unless it.closed? }
      end

      # Starts a program that outlives the launcher, in its own session, with nothing of the launcher's terminal.
      def spawn_detached(*argv, env: {}, chdir: Dir.pwd, log: File::NULL, unsetenv_others: false)
        return false if demo?

        pid = Process.spawn(env, *argv.map(&:to_s), chdir: chdir.to_s, unsetenv_others:, close_others: true, pgroup: true,
          in: File::NULL, out: [ log.to_s, File::WRONLY | File::APPEND | File::CREAT, 0o600 ], err: [ :child, :out ])
        Process.detach(pid)
        true
      rescue SystemCallError
        false
      end

      private
        def demo? = ENV["BRAIN_DEMO"] == "1"

        def left(deadline) = [ deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0 ].max

        # A tool that exits without reading its stdin is judged by its status, not by the broken pipe.
        def give(input, text)
          input.write(text.to_s) if text
        rescue Errno::EPIPE
          nil
        ensure
          input.close
        end
    end
  end
end

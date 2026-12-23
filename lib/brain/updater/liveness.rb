# frozen_string_literal: true

module Brain
  module Updater
    # Whether a process still runs, as script/install's process_running judges it: signalable and not a zombie. kill(0)
    # also answers for a process that exited and that its parent has not reaped: where nothing reaps a detached Brain (a
    # container with no init, #277, #286) it stays a zombie for good. A zombie holds no file, lock or port, so it has
    # stopped. The launcher's stop and the update's job both ask here. Plain Ruby, and the updater's library needs
    # nothing outside its own folder.
    module Liveness
      # The process state `ps` prints. The launcher hands in its own runner's, bounded by its deadline.
      PS = ->(pid) { IO.popen([ "ps", "-o", "stat=", "-p", pid.to_s ], err: File::NULL, close_others: true, &:read) }

      module_function

      def alive?(pid, ps: PS)
        return false unless pid.is_a?(Integer) && pid.positive?

        Process.kill(0, pid)
        !zombie?(pid, ps:)
      rescue Errno::ESRCH
        false
      rescue Errno::EPERM
        true
      end

      # /proc first, read as a file; else ps, as an argument list.
      def zombie?(pid, ps: PS)
        status = "/proc/#{pid}/status"
        state = File.readable?(status) ? File.read(status)[/^State:\s*(\S)/, 1] : ps.call(pid).to_s.strip[0]
        state == "Z"
      rescue SystemCallError, IOError
        false
      end
    end
  end
end

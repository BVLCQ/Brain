# frozen_string_literal: true

module Brain
  module Updater
    # Which boot of the machine this is, so a journal written before a power loss or a logout-and-reboot is never read as the
    # work of a process that still lives: a pid can be recycled, a boot id cannot. Linux has one in /proc; macOS has the
    # time of boot in `kern.boottime` (its whole seconds, which do not move while the machine is up). nil when neither
    # can be read, and a nil never counts as a different boot.
    module Boot
      LINUX = "/proc/sys/kernel/random/boot_id"

      module_function

      def id
        if File.readable?(LINUX)
          File.read(LINUX).strip
        else
          out = IO.popen([ "/usr/sbin/sysctl", "-n", "kern.boottime" ], err: File::NULL, close_others: true, &:read)
          out[/sec\s*=\s*(\d+)/, 1]
        end
      rescue SystemCallError, IOError
        nil
      end
    end
  end
end

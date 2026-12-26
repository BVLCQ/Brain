# frozen_string_literal: true

module Brain
  module Demo
    # What ends a demo's Brain when its supervisor is gone, however it went: the supervisor holds the other end of its standard
    # input and never writes there, so the end of that input is the supervisor's death. The process then kills its own group,
    # which it leads and which holds only what it started; no pid is ever looked up, so none can be somebody else's.
    module Leash
      # The descriptor the demo's lock comes in on (Folder::BRAIN_LOCK). A fork keeps it, so Solid Queue's processes hold the
      # lock too; a program started by one of them does not.
      LOCK_FD = 3

      module_function

      def hold!(input: $stdin)
        raise "not the leader of a group of its own" unless Process.getpgrp == Process.pid

        IO.for_fd(LOCK_FD, autoclose: false).close_on_exec = true
        Thread.new do
          input.read
          Process.kill("KILL", 0)
        end
      end
    end
  end
end

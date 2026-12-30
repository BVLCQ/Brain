# frozen_string_literal: true

# Runs beside a start that loads native code (Watchdog): `ruby deadline.rb <seconds>`, with the end of a pipe as its input. A word there, or
# its end, says the start is done or gone. When neither came in those seconds, its parent answers nobody, not even its own watchdog, and is
# killed: the service manager starts Brain again. Nothing but Ruby is loaded.

parent = Process.ppid
seconds = Integer(ARGV.fetch(0))
seconds.times { exit if $stdin.wait_readable(1) }

if Process.ppid == parent && parent > 1
  warn "brain: the start hangs in a native extension's code and answers nothing; ended. The next start leaves the extension out"
  Process.kill(:KILL, parent)
end

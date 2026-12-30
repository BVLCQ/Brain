# frozen_string_literal: true

# Runs beside a start that loads native code (Watchdog): `ruby deadline.rb <the server's pid> <seconds>`, with the end of a pipe as its input.
# The server's own watchdog writes there at each tick, and a "." when the start is done; the end of the pipe says the server is gone. When nothing
# came for that many seconds, no thread of the server's runs, not even its watchdog, and it is killed: the service manager starts Brain again. Only
# its own parent is, and only while it is the server it was told of. Nothing but Ruby is loaded.

server, seconds = ARGV.map { Integer(it) }
silent = 0
while silent < seconds
  if $stdin.wait_readable(1)
    said = $stdin.read_nonblock(4096, exception: false)
    exit if said.nil? || said.to_s.include?(".")
    silent = 0
  else
    silent += 1
  end
end

if Process.ppid == server
  warn "brain: the start hangs in a native extension's code and answers nothing; ended. The next start leaves the extension out"
  Process.kill(:KILL, server)
end

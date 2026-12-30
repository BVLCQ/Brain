# frozen_string_literal: true

# Runs beside a check of a native extension (Check): `ruby leash.rb`, with the end of a pipe as its input. It is told the check's process group,
# and a "." once the check is over. The end of the pipe with no "." says that whoever ran the check is gone, however it went (KILL runs no
# `ensure`), and what is left of the group is killed. The extension's own process could not hold the leash: a hang in C runs no thread of it.
# Nothing but Ruby is loaded.

group = $stdin.gets.to_i
begin
  Process.kill(:KILL, -group) if $stdin.read.empty? && group > 1
rescue Errno::ESRCH, Errno::EPERM
  nil # it is gone already
end

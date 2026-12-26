# Whenever Solid Queue's worker starts, what a demo left when it was cut short is deleted (Demo.sweep): its supervisor was
# killed, or the computer stopped. One that still runs stays: a demo outlives a restart of the Brain that opened it, but under systemd.
SolidQueue.on_worker_start do
  Rails.application.reloader.wrap { Demo.sweep }
end

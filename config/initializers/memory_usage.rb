# A fold of the memory server's usage missed while Brain was closed runs as soon as Solid Queue is up, not at the next look
# (Memory::UsageFold.catch_up): the server goes on deleting. A worker the supervisor replaced looks again, and finds the
# day done.
SolidQueue.on_worker_start do
  Rails.application.reloader.wrap { Memory::UsageCatchUpJob.perform_later }
end

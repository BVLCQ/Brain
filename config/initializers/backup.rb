# The backup's live job (Backup.define) is a kind defined each time the app is prepared, so `Run.start` knows it before
# anything else loads the file, and again after a reload in development.
Rails.application.config.to_prepare { Backup.define }

# The first start after a restore tells what it came to, and asks for what follows it, as soon as Solid Queue is up.
SolidQueue.on_worker_start do
  Rails.application.reloader.wrap { Backup::Restore.settle_later }
end

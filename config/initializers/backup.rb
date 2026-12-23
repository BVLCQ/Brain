# The backup's live job (Backup.define) is a kind defined each time the app is prepared, so `Run.start` knows it before
# anything else loads the file, and again after a reload in development.
Rails.application.config.to_prepare { Backup.define }

# The first start on the databases a restore brought closes what waited in them, and what the owner had closed since that day,
# before Brain answers a request or runs a job (Backup::Restore.arrive). When it cannot, Brain does not start: the program that
# switched puts today's Brain back, and with that program gone a clean exit keeps the service manager from starting it again
# and again.
Rails.application.config.after_initialize do
  if Brain::NativeExtensions.boot?
    begin
      Backup::Restore.arrive
    rescue StandardError => error
      warn "brain: not starting: what waited in the restored Brain, or was closed before it, could not be closed (#{error.class}: #{error.message}); the next start tries again."
      exit 0
    end
  end
end

# The first start after a restore tells what it came to, and asks for what follows it, as soon as Solid Queue is up.
SolidQueue.on_worker_start do
  Rails.application.reloader.wrap { Backup::Restore.settle_later }
end

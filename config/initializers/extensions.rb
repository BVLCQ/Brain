# Loads the official extensions' manifests and points (spec/11), on boot and on every code reload, then registers the
# native local extensions this start required (N-06, spec/11 §8), each alone, then the packages in the data folder (N-03,
# spec/11 §7), where one that breaks a rule is left out with its reason and never stops the boot.
Rails.application.config.to_prepare do
  Brain::Extensions.load_official
  Brain::NativeExtensions.register(Brain::Extensions.registry)
  if Rails.application.initialized?
    Brain::NativeExtensions.tell_refused
    Brain::Extensions::Declarative.register(Brain::Extensions.registry)
    AutoSync.define
  end
end

# At a start, what needs the texts waits for this: Rails sets the locale and reads them only after the block above. A native
# registers there, where Rails still takes its routes and views, and why one was left out is told here (#375); a package is
# judged against the Core's texts (the names it may not take) and refused in them. Auto-sync's round is defined again, with the
# routines the packages brought.
Rails.application.config.after_initialize do
  Extension::Shelf.mend
  Extension::Shelf.finish_leaving
  Brain::NativeExtensions.tell_refused
  Brain::Extensions::Declarative.register(Brain::Extensions.registry)
  AutoSync.define
end

# A key whose host a package changed is cleared as soon as Solid Queue is up (R8, Extension::Network): until then no request takes it.
SolidQueue.on_worker_start do
  Rails.application.reloader.wrap { Extension.clear_stray_keys }
end

# The start is done: the native extensions' crash marks are cleared, and a server brings the rows in line with what loaded
# and turns back on, one by one, what an update saved (Extension::NativesJob).
Rails.application.config.after_initialize do
  if Brain::NativeExtensions.boot?
    Brain::NativeExtensions.booted!
    state = Brain::NativeExtensions.state.read
    if state["developer_mode"] || state["restore"] || state["failed"].any?
      begin
        Extension::NativesJob.perform_later
      rescue StandardError => error
        Rails.logger.warn("native extensions: the job after the start was not enqueued: #{error.class} #{Brain::Commands::Logged.place(error)}")
      end
    end
  end
end

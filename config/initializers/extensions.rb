# Loads the official extensions' manifests and points (spec/11), on boot and on every code reload, then registers the
# native local extensions this start required (N-06, spec/11 §8), each alone, then the packages in the data folder (N-03,
# spec/11 §7), where one that breaks a rule is left out with its reason and never stops the boot.
Rails.application.config.to_prepare do
  Brain::Extensions.load_official
  Brain::NativeExtensions.register(Brain::Extensions.registry)
  Brain::Extensions::Declarative.register(Brain::Extensions.registry) if Rails.application.initialized?
end

# At a start, the packages wait for this: Rails sets the locale and reads the Core's texts only after the block above, and a
# package is judged against those texts (the names it may not take) and refused in them.
Rails.application.config.after_initialize do
  Brain::Extensions::Declarative.register(Brain::Extensions.registry)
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
        Rails.logger.warn("native extensions: the job after the start was not enqueued: #{error.class}: #{error.message}")
      end
    end
  end
end

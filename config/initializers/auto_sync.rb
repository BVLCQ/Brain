# Auto-sync's round (AutoSync.define) is a kind of live job defined each time the app is prepared, so `Run.start` knows it
# before anything else loads this file, and again after a reload in development, when Run comes back empty. Its steps are
# the routines the loaded extensions registered (P4-12), and the initializers run in alphabetical order, this file before
# the extensions' (`extensions.rb`), so the first prepare of a boot loads them here when nobody has yet. The words of the
# extension steps are checked once the app's texts are on (AutoSync.check_step_labels).
Rails.application.config.to_prepare do
  Brain::Extensions.load_official if Brain::Extensions.registry.manifests.empty?
  AutoSync.define
end

Rails.application.config.after_initialize do
  AutoSync.check_step_labels
end

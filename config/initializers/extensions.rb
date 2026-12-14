# Loads the official extensions' manifests and points (spec/11), on boot and on every code reload.
Rails.application.config.to_prepare do
  Brain::Extensions.load_official
end

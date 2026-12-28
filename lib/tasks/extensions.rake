namespace :extensions do
  desc "Write the contract snapshot of every official extension's exports (spec/11 §11)"
  task contracts: :environment do
    Brain::Extensions::Contract.new(Brain::Extensions.registry.manifests, Rails.root.join(Brain::Extensions::Contract::SNAPSHOTS)).write
  end

  desc "Turn on the package a preview is of, in the demo's own folder (`brain extensions preview`)"
  task preview: :environment do
    DemoContent.preview
  end
end

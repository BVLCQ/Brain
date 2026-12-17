namespace :commands do
  desc "Write the snapshot of the command catalog (spec/03 §7); a change to a command updates it in the same commit"
  task snapshot: :environment do
    Rails.root.join(Brain::Commands::Catalog::SNAPSHOT).tap do |path|
      path.dirname.mkpath
      path.write("#{JSON.pretty_generate(Brain::Commands::Catalog.snapshot)}\n")
    end
  end
end

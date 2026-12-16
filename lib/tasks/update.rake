namespace :brain do
  namespace :update do
    # What `brain open` asks for in the background when the icon is clicked (spec/08 §3 step 2, §5). It only looks.
    desc "Look for a newer Brain release and keep what it found (spec/08 §5)"
    task check: :environment do
      found = Update::Check.run
      puts found ? "available: #{found["version"]}" : "up to date"
    end

    # The Core's health after an update switched to this version (spec/08 §5), run by the detached updater with this
    # release's own code: the instance folder and the databases, and nothing of the extensions, so a local extension that
    # fails to load never switches an update back. Exit 0 when the Core is sound.
    desc "Judge the Core's health after an update (exit 1 when it is not sound; bin/brain-updater)"
    task health: :environment do
      expected = ENV["BRAIN_UPDATE_EXPECT_VERSION"].presence
      abort "this is version #{Brain::Constants::VERSION}, not the #{expected} the update installed" if expected && expected != Brain::Constants::VERSION

      findings = [ Health::Checks.instance, Health::Checks.database ]
      broken = findings.select { it.level == "erro" }
      puts findings.map { "#{it.check}: #{it.level}" }
      abort "the Core is not sound: #{broken.map(&:check).to_sentence}" if broken.any?
    end
  end
end

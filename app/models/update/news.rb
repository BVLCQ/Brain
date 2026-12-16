# Novidades (B-15): one sentence per version, newest first. The versions already installed come from the CHANGELOG.md the
# running release carries; the one the last check found, from the CHANGELOG.md it published.
module Update::News
  Version = Data.define(:version, :date, :sentence, :changes, :state)

  class << self
    # `state` is `installed`, `available` or nil (an older version, already behind).
    def versions(state: Update.state)
      available = state.available&.fetch("version")
      entries = state.news.map { Update::Changelog::Entry.new(version: it["version"], date: it["date"], sentence: it["sentence"], changes: it["changes"]) }
      entries = (entries + Update::Changelog.read(Rails.root.join("CHANGELOG.md"))).uniq(&:version)
      # The installed version and the one waiting are always listed, with no sentence yet when no changelog told one.
      [ Update.installed_version, available ].compact.each do |version|
        entries << Update::Changelog::Entry.new(version:, date: nil, sentence: "", changes: []) if entries.none? { it.version == version }
      end
      entries = entries.reject { Update.newer?(it.version, than: available || Update.installed_version) }

      entries.sort_by { Gem::Version.new(it.version) }.reverse.map do |entry|
        status = if entry.version == Update.installed_version then :installed elsif entry.version == available then :available end
        Version.new(version: entry.version, date: entry.date, sentence: entry.sentence, changes: entry.changes, state: status)
      end
    end

    # The sentence of a version, for the stat under "Disponível".
    def sentence_of(version, state: Update.state)
      versions(state:).find { it.version == version }&.sentence.presence
    end
  end
end

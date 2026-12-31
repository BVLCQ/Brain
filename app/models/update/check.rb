# Looks for a newer release (spec/08 §5): once a day (`Update::CheckJob`), when the icon is clicked
# (`bin/rails brain:update:check`, started by `brain open`) and when the owner asks on Atualização. It reads the feed,
# the release's `SHA256SUMS`, its CHANGELOG.md and its SIZES.json through Outbound (purpose `update.check`), keeps what it found in
# `<data>/update/state.json`, and never downloads a package. Anyone present may ask: it only looks.
class Update::Check
  Release = Data.define(:version, :tag, :assets)

  FEED_HEADERS = { "Accept" => "application/vnd.github+json", "User-Agent" => "Brain/#{Brain::Constants::VERSION}" }.freeze
  TAG = /\Av(3\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*))\z/
  MAX_FEED_BYTES = 5.megabytes
  MAX_TEXT_BYTES = 2.megabytes
  UNREACHED = [ Outbound::Refused, Outbound::TooManyRedirects, Outbound::TooLarge, SocketError, SystemCallError, IOError,
    Timeout::Error, OpenSSL::SSL::SSLError, JSON::ParserError, Net::ProtocolError, Net::HTTPBadResponse ].freeze

  # How long a look answers for who asks again.
  FRESH = 1.minute

  def self.run(...) = new(...).run

  # For who asks by a press or a command: a look less than a minute old answers, and the feed is asked nothing. One that did not reach
  # the feed is no answer: he is told to look at his connection and try again. Says whether it was that one; what it found, or why it
  # could not read it, is in the state.
  def self.run_unless_fresh
    return true if Update.state.answered_at&.then { (FRESH.ago..Time.current).cover?(it) }

    run
    false
  end

  # Answers the state's `available` (nil when the installed version is the newest), after writing the state. A feed that
  # cannot be read is a state of its own, with the key of why, and the last good answer stays.
  def run
    release = newest
    found = release && describe(release)
    news = found ? changelog_of(release, found) : []
    found["service_files"] = service_files_of(release, found) if found
    state.write(base.merge("checked_at" => Time.current.utc.iso8601, "error" => nil, "available" => found, "news" => news.presence || base["news"]))
    found
  rescue *UNREACHED => error
    Rails.logger.info("update check failed: #{error.class}")
    state.write(base.merge("attempted_at" => Time.current.utc.iso8601, "error" => error_key(error)))
    nil
  end

  private
    def state = Update.state

    def base = state.read.except("error")

    def newest
      return nil unless Update.platform

      releases = JSON.parse(fetch(Update::Source.url, headers: FEED_HEADERS, limit: MAX_FEED_BYTES))
      raise Net::HTTPBadResponse, "no list from the release feed" unless releases.is_a?(Array)

      releases.filter_map { release_from(it) if it.is_a?(Hash) }.select { Update.newer?(it.version) }.max_by { Gem::Version.new(it.version) }
    end

    def release_from(entry)
      version = TAG.match(entry["tag_name"].to_s)&.[](1) or return
      return if entry["draft"] || entry["prerelease"]

      assets = Array(entry["assets"]).filter_map { [ it["name"], it["browser_download_url"] ] if it.is_a?(Hash) }.to_h
      package = "#{Update.release_name(version)}.tar.gz"
      Release.new(version:, tag: entry["tag_name"], assets:) if assets.key?(package) && assets.key?("SHA256SUMS")
    end

    def describe(release)
      name = "#{Update.release_name(release.version)}.tar.gz"
      { "version" => release.version, "tag" => release.tag, "package" => name, "package_url" => release.assets.fetch(name),
        "sums_url" => release.assets.fetch("SHA256SUMS"), "signature_url" => release.assets["SHA256SUMS.sig"],
        "passages_url" => release.assets[Brain::Updater::Passages::NAME] }
    end

    def changelog_of(release, found)
      vouched(release, found, "CHANGELOG.md").then { it ? Update::Changelog.parse(it).map { |version| version.to_h.stringify_keys } : [] }
    end

    # What the version writes in the files that start Brain, as one digest per system and role (Brain::Launcher::ServiceFiles.fingerprints):
    # the page says before the press that they change. nil when the release does not say, or that one file cannot be had: the version is
    # found all the same.
    def service_files_of(release, found)
      sizes = JSON.parse(vouched(release, found, "SIZES.json") || "{}")
      sizes["service_files"] if sizes.is_a?(Hash) && sizes["service_files"].is_a?(Hash)
    rescue *UNREACHED => error
      Rails.logger.info("update check: no SIZES.json: #{error.class}")
      nil
    end

    # One of the release's small files, read only when the release's own SHA256SUMS vouches for it.
    def vouched(release, found, name)
      url = release.assets[name] or return
      @sums ||= Brain::Updater::Package.sums(fetch(found["sums_url"], limit: MAX_TEXT_BYTES))
      text = fetch(url, limit: MAX_TEXT_BYTES)
      text if @sums[name] == Digest::SHA256.hexdigest(text)
    end

    def fetch(url, headers: {}, limit:)
      into = StringIO.new(+"".b)
      response = Outbound.get("update.check", url, payload_class: "none", headers: headers.merge("User-Agent" => FEED_HEADERS["User-Agent"]), into:, limit:)
      raise Net::HTTPBadResponse, "#{response.code} from the release feed" unless response.is_a?(Net::HTTPSuccess)

      into.string.force_encoding(Encoding::UTF_8)
    end

    def error_key(error)
      case error
      when Outbound::Refused then "refused"
      when SocketError, SystemCallError, Timeout::Error, IOError, OpenSSL::SSL::SSLError then "offline"
      else "unreadable"
      end
    end
end

# Where releases come from, and who may vouch for them. The feed is the public mirror's GitHub Releases over https; the
# owner's own mirror or a fixture server is `BRAIN_UPDATE_URL` (https, or loopback). A signature is required whenever a
# public key is configured: `BRAIN_UPDATE_PUBLIC_KEY` names a PEM file, else `config/release_signing_key.pem` of the running
# version, so a release's key vouches for the next; when the key changed, the papers of passage the release brings lead from
# the key held here to the one that signed it (Brain::Updater::Passages). Without a key, the SHA-256 of `SHA256SUMS` is all there is, and it
# guards against a damaged download, not against a hand that swaps both files.
module Update::Source
  DEFAULT_URL = "https://api.github.com/repos/BVLCQ/Brain/releases"
  # Where GitHub sends a release asset: its own CDN, named here so the redirect is allowed and listed, and nothing else is.
  GITHUB_ASSET_HOSTS = %w[ github.com objects.githubusercontent.com release-assets.githubusercontent.com ].freeze

  class << self
    # The running version's own key, whether it ships or not.
    attr_writer :shipped_key

    def shipped_key = @shipped_key || Rails.root.join(Brain::Updater::Passages::KEY_FILE)

    def url = ENV["BRAIN_UPDATE_URL"].presence || DEFAULT_URL

    # The hosts an update call may reach: the feed's, and GitHub's asset hosts when the feed is GitHub's.
    def hosts
      feed = URI(url).hostname.to_s.downcase
      [ feed, *(GITHUB_ASSET_HOSTS if feed == "api.github.com") ]
    rescue URI::InvalidURIError
      []
    end

    # Whether a loopback address is the feed itself, port included: a fixture server or the owner's own mirror on this
    # machine. Brain's other services on loopback (the installed Brain, Hindsight, LM Studio) are not.
    def feed_on_loopback?(uri)
      feed = URI(url)
      feed.hostname.to_s.downcase == uri.hostname.to_s.downcase && feed.port == uri.port
    rescue URI::InvalidURIError
      false
    end

    # Whether the running version's own key is the one that vouches, and so its own papers say which keys it left. A key that
    # was named is his to change: Brain keeps no memory of it.
    def shipped_key_vouches? = named_key.nil? && shipped_key.file?

    # The key a release that brings `papers` must be signed by, as a PEM: the one held here, or the one they lead to from it.
    # Nil when none is configured.
    def key_for(papers)
      if (held = public_key)
        own = shipped_key_vouches? ? Brain::Updater::Passages.read(shipped_key.dirname.join(Brain::Updater::Passages::NAME)) : ""
        Brain::Updater::Passages.new(papers).follow(held, own:)
      end
    rescue Brain::Updater::Passages::Invalid => error
      raise Brain::Updater::Package::Refused.new(:signature, error.message)
    end

    # The public key's PEM, or nil when none is configured. A key that was named and cannot be read refuses the update:
    # silently checking nothing would turn the signature off without the owner knowing.
    def public_key
      if (named = named_key)
        pem = Pathname(named).read
        raise Brain::Updater::Package::Refused.new(:signature, "BRAIN_UPDATE_PUBLIC_KEY is empty") if pem.blank?

        pem
      elsif shipped_key.file?
        shipped_key.read
      end
    rescue SystemCallError
      raise Brain::Updater::Package::Refused.new(:signature, "BRAIN_UPDATE_PUBLIC_KEY names a file that cannot be read")
    end

    private
      def named_key = ENV["BRAIN_UPDATE_PUBLIC_KEY"].presence
  end
end

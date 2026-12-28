# Where the catalog is: the public repository's files, over https, with no redirect followed. `BRAIN_CATALOG_URL` names another one
# (https, or loopback), for a test catalog. A request names none of his extensions, nor which version asks. That it
# is made does say something, to GitHub and to who watches the network: this address runs Brain, and has a package of others, or had
# one that the list turned off.
module Extension::Catalog::Source
  DEFAULT_URL = "https://raw.githubusercontent.com/BVLCQ/brain-extensions"
  # Not compressed: the length the answer states is then the text's own, which tells one that was cut short.
  HEADERS = { "Accept" => "text/plain", "Accept-Encoding" => "identity", "User-Agent" => "Brain" }.freeze
  # Seconds: for each wait, and for the whole answer.
  WAIT = 10
  WHOLE = 30

  class << self
    def url = ENV["BRAIN_CATALOG_URL"].presence || DEFAULT_URL

    # The one place its purpose may reach (Outbound::Policy): the catalog's own host and port, on this machine too.
    def at?(uri)
      home = URI(url)
      [ home.hostname.to_s.downcase, home.port ] == [ uri.hostname.to_s.downcase, uri.port ]
    rescue URI::InvalidURIError
      false
    end

    # The file's text, whole, or Extension::Catalog::Unreadable: an answer cut short would be a shorter list that reads well, and
    # Net::HTTP says nothing of one.
    def fetch(path, limit:)
      into = StringIO.new(+"".b)
      response = Outbound.request(Extension::Catalog::PURPOSE, "#{url.chomp("/")}/#{path}", payload_class: "none", headers: HEADERS, into:, limit:,
        deadline: Process.clock_gettime(Process::CLOCK_MONOTONIC) + WHOLE, timeout: WAIT)
      text = into.string.force_encoding(Encoding::UTF_8)
      whole = response["content-length"].nil? || response["content-length"].to_i == text.bytesize
      raise Extension::Catalog::Unreadable, "#{response.code} from the catalog" unless response.code == "200" && whole && text.valid_encoding?

      text
    end
  end
end

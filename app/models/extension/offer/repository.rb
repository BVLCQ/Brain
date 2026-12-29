# A public repository, by the `https` address he gave (P7-06b, ADR-0030 item 56). Nobody pinned it, so Brain asks which commit it is at now,
# reads that one (Extension::Commit), and shows it. No redirect is followed, and the name is judged by where it leads before
# anything is asked (Outbound::Address), so an address never leads Brain to this machine nor to his network.
class Extension::Offer::Repository
  PURPOSE = "extensions.repository"
  MAX_LENGTH = 300
  # A name of the internet's, as a package's hosts are, with no user, password, port, query or anything a reader would not see whole.
  ADDRESS = %r{\Ahttps://([a-z0-9.-]+)((?:/(?!\.{1,2}(?:/|\z))[A-Za-z0-9._~-]+)+)/?\z}i
  # What is no folder's address: another protocol, or git's own way of writing one.
  ELSEWHERE = %r{\A\s*(?:[a-z][a-z0-9+.-]+://|[\w.-]+@[\w.-]+:)}i

  def self.address?(text) = text.dup.force_encoding(Encoding::UTF_8).then { it.valid_encoding? && ELSEWHERE.match?(it) }

  def initialize(text, commit: nil)
    host, path = text.to_s.strip.match(ADDRESS)&.captures if text.to_s.length <= MAX_LENGTH
    Brain::Extensions::Declarative.refuse :offer_address unless host && Brain::Extensions::Manifest::HOST.match?(host.downcase)

    @url = "https://#{host.downcase}#{path.delete_suffix(".git")}"
    @commit = Extension::Commit.new(repo: @url, sha: commit, purpose: PURPOSE)
  end

  def place = { "from" => "git", "url" => @url }
  def texts = @commit.texts
  # Known once the texts were read.
  def commit = @commit.sha
  def passed = @commit.passed
  def inside = @commit.subdir.presence&.then { Brain::Extensions::Declarative.quote(it.dup.force_encoding(Encoding::UTF_8).scrub("?")) }
end

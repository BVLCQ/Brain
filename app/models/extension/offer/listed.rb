# The newer version of one he has from the catalog, as the catalog has it now (P7-06c, ADR-0030 item 60): both its files are read again, the
# list of the removed first, and the files of the commit are those it admitted or none. A version that is not newer is no update: the
# catalog takes a new pin only with a higher one.
class Extension::Offer::Listed
  Declarative = Brain::Extensions::Declarative

  attr_reader :entry

  def initialize(extension)
    @entry = Extension::Catalog.entry_now(extension.name)
    Declarative.refuse :offer_same if @entry["digest"] == extension.content_digest
    Declarative.refuse :offer_older, version: @entry["version"], had: extension.version unless extension.newer?(@entry["version"])

    @commit = Extension::Commit.new(repo: @entry["repo"], sha: @entry["sha"], subdir: @entry["subdir"])
  end

  def place = Extension::Installable::CATALOG
  def commit = @commit.sha
  def inside = nil
  def passed = @commit.passed

  def texts
    @commit.texts.tap { Declarative.refuse :install_digest unless Declarative::Package.digest_of(it) == @entry["digest"] }
  end
end

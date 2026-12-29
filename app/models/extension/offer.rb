# A package that nobody checked, between the reading of it and his press (P7-06b, N-04, R3, ADR-0030 items 54 to 57): the very texts that
# came from a folder of his (Offer::Folder) or from a Git address he gave (Offer::Repository), read once and judged as an install judges them.
# The dialog is made from them alone, and they are what his press installs (Offer::Installation), so a folder or a repository that changes
# meanwhile changes nothing.
#
# They wait in `<data>/extensions-offered/`, in one file each that is his alone and that no start reads: for an hour, and the last few only.
class Extension::Offer
  Declarative = Brain::Extensions::Declarative

  LIFE = 1.hour
  KEPT = 5
  TOKEN = /\A\h{32}\z/

  class << self
    # Reads what he named, a folder or a Git address, and answers the offer.
    def take(text)
      refuse_others
      keep(Repository.address?(text.to_s) ? Repository.new(text) : Folder.new(text))
    end

    # The same, of the place one he has came from: the folder as it is now, or the repository at the commit he has.
    def again(name)
      refuse_others
      extension = Extension.find_by(name:)
      Declarative.refuse :offer_no_place unless extension&.his_place?

      place = extension.place
      keep(place["from"] == "git" ? Repository.new(place["url"], commit: extension.pinned_commit) : Folder.new(place["path"]))
    end

    # Another version of one he has, from where he has it (P7-06c): the catalog, the folder as it is now, or the commit its repository is at now.
    def newer(name)
      refuse_others
      extension = Extension.find_by(name:, kind: "declarative")
      Declarative.refuse :offer_no_place unless extension&.place && extension.content_digest

      place = extension.place
      source = { "catalog" => -> { Listed.new(extension) }, "folder" => -> { Folder.new(place["path"]) }, "git" => -> { Repository.new(place["url"]) } }.fetch(place["from"]).call
      keep(source) do |found, digest|
        Declarative.refuse :offer_other, title: found unless found == name
        Declarative.refuse :offer_same if digest == extension.content_digest && !extension.reinstallable?(digest, place:)
      end
    end

    def find(token)
      held = file(token).read if TOKEN.match?(token.to_s) && folder && fresh?(file(token).path)
      new(token, held) if held.present?
    end

    # What waited too long goes, what a write that died left with it, and all but the last few.
    def sweep
      return unless folder&.directory? && !folder.symlink?

      fresh, stale = folder.children.partition { fresh?(it) }
      whole = fresh.select { it.extname == ".json" }.sort_by(&:mtime)
      (stale + whole[...-KEPT].to_a).each { FileUtils.rm_f(it) }
    rescue Errno::ENOENT # the page and the job sweep at once: the other one took it
    end

    # Only he, on the page: an agent may bring him here, and a skill of the package may be what asks the agent.
    def refuse_others(why = "install_owner")
      Demo.refuse_inside
      return if Current.voice == "owner" && Current.via == "ui" && Current.undoing.nil?

      raise Brain::Error::ForbiddenPresence, I18n.t(why, scope: "extensions.refusals")
    end

    # All that a package is and asks for, as its own files say it: one list for the dialog, for its fingerprint, and for what is held to it.
    def facts_of(package)
      { **Extension::Catalog::Index.said_by(package), "digest" => package.digest, "records" => package.types.map { package.texts.dig("records", it.name, "name") || it.name }, "doubts" => package.doubts.map(&:message),
        "types" => Extension::Difference.forms_of(package), "skills" => Extension::Skills.texts_of(package) }
    end

    private
      def keep(source)
        texts = sound(source.texts)
        held = { "place" => source.place, "commit" => source.commit, "inside" => source.inside, "passed" => source.passed, "entry" => source.try(:entry), "texts" => texts, "facts" => { "name" => name_in(texts), "digest" => Declarative::Package.digest_of(texts) } }.compact
        yield held["facts"]["name"], held["facts"]["digest"] if block_given?
        held["facts"] = facts_of(new(nil, held).installation.look)

        SecureRandom.hex(16).then do |token|
          folder.mkpath(mode: 0o700)
          file(token).write(held)
          sweep
          new(token, held)
        end
      rescue Brain::DiskRefusal, SystemCallError => error
        Rails.error.report(error, handled: true)
        Declarative.refuse :offer_disk
      end

      # A repository's bytes had no judge yet: they are text, and no more than a package may have, before any of them is read or written.
      def sound(texts)
        Declarative.refuse :package_too_big, limit: Declarative::Files::MAX_BYTES / 1.kilobyte if texts.values.sum(&:bytesize) > Declarative::Files::MAX_BYTES

        texts.to_h do |path, text|
          text = text.dup.force_encoding(Encoding::UTF_8)
          Declarative.refuse :package_encoding, file: path unless text.valid_encoding?
          [ path.dup.force_encoding(Encoding::UTF_8), text ]
        end
      end

      def name_in(texts)
        manifest = Declarative::StrictYaml.load(texts.fetch(Declarative::Package::MANIFEST), file: Declarative::Package::MANIFEST)
        name = manifest["name"] if manifest.is_a?(Hash)
        name.is_a?(String) && Brain::Extensions::Manifest::NAME.match?(name) ? name : Declarative.refuse(:package_name)
      end

      def folder = Declarative.root&.then { it.dirname.join("#{it.basename}-offered") }
      def file(token) = Update::State.new(folder.join("#{token}.json"))

      # A clock that was turned back does not keep one for ever.
      def fresh?(path) = path.exist? && (Time.now - path.mtime).abs < LIFE
  end

  attr_reader :token

  def initialize(token, held)
    @token, @held = token, held
  end

  def to_param = token
  def name = facts["name"]
  def facts = @held["facts"]
  def texts = @held["texts"]
  def doubts = facts["doubts"]
  def records = facts["records"]
  # Where it came from: `from` is `folder`, with its `path`, or `git`, with its `url`.
  def place = @held["place"]
  def commit = @held["commit"]
  # The folder of the repository it was found in; nil at its top.
  def inside = @held["inside"]
  # The files beside it, at the top of its repository, that are no part of it and are not installed (Extension::Commit::BESIDE).
  def passed = @held["passed"].to_a
  def git? = place["from"] == "git"
  # The catalog's entry of it, when that is where it came from.
  def entry = @held["entry"]

  # As the store's cards say what one of the catalog asks for.
  def card
    @card ||= Extension::Store::Card.new(**facts.slice("name", "title", "summary", "version", "category", "digest", "asks", "requires_brain").symbolize_keys,
      author: entry&.dig("repo")&.split("/")&.at(3), repo: entry ? entry["repo"] : place["url"], sha: commit, shown:, installed: row.present? && !again? && !update?, again: again?, newer: nil)
  end

  # Of all the dialog says, his press has this back: what would become of one he has already, whether the catalog has another, and what is
  # kept under the name too.
  def shown = Digest::SHA256.hexdigest(JSON.generate([ @held.except("texts"), again?, back_on?, namesake?, kept&.shown, difference&.shown ]))

  # What a removed one of the name left, which this one would find.
  def kept = Extension::Kept.of(name, place)

  # Whether it takes the place of one that came from the same place and broke, which comes back with its switch as he left it.
  def again? = row&.reinstallable?(facts["digest"], place:) || false
  def back_on? = again? && row.enabled

  # Whether it takes the place of another version of one that came from the same place, and what that changes.
  def update? = row&.updatable?(facts["digest"], place:) || false
  def difference = (Extension::Difference.new(row, had, facts) if update?)
  # The version he has, as it says it; and whether he has it on.
  def had_version = row.version
  def on? = row&.enabled || false
  # Whether the folder that is there now is set aside, with what it has that Brain did not put there.
  def sets_aside? = (again? || update?) && Extension::Shelf.there?(name) && Extension::Shelf.digest_of(name) != row.content_digest
  # Whether what he has is of this version already, by its number, or of a later one: a folder or a repository may go back.
  def not_newer? = !row.newer?(facts["version"])

  # Whether the catalog has another by this name: this one is not it.
  def namesake? = Extension::Catalog.entry(name).then { it.present? && it["digest"] != facts["digest"] }

  def installation(...) = (update? ? Replacement : Installation).new(self, ...)

  private
    # What he has is asked each time, since it may have changed between the dialog and the step that goes by it.
    def row = Extension.uncached { Extension.find_by(name:) }

    # What the version he has says of itself; nil when it is not loaded.
    def had = Brain::Extensions.registry.packages[name]&.then { self.class.facts_of(it) if it.digest == row.content_digest }
end

# Removing an extension that did not ship with Brain, as its dialog shows it and as his press does it (P7-06e, N-07, R14, spec/11 §5.6 and §9,
# ADR-0030 items 71 to 74): what leaves, dependents first; how many records stay, by type; what becomes of its key and of its folder. The press has
# back the fingerprint of all that (`shown`), and is refused when any of it is another by then.
#
# 1. The export of the records, when he left it marked, of each extension that leaves. One that fails removes nothing.
# 2. All is judged again inside the transaction of the rows and their events, the records exported against those that are there too.
# 3. The folders leave once that is told (Extension::Shelf.take_away), or at the next start when Brain dies first.
class Extension::Removal
  # `folder` is what becomes of it: `gone`, `aside` when it has something Brain did not put there, `his` when he put it there himself, or `none`.
  Leaving = Data.define(:name, :title, :kind, :on, :version, :digest, :types, :keys, :skills, :folder)

  attr_reader :name, :exports, :removed

  # `with_dependents` is the press of the button that names them all, and `export` the box.
  def initialize(name, shown: nil, with_dependents: false, export: false)
    @name, @shown, @with_dependents, @export = name.to_s, shown.to_s, with_dependents, export
    @exports, @removed = [], []
  end

  def there? = row.present?
  # Those that ship with Brain are turned off, never removed, and a native is a folder of his own.
  def possible? = row&.kind == "declarative" && strangers.empty?
  def official? = row ? row.kind == "official" : Brain::Extensions.registry.manifest(name).present? && !Brain::Extensions.registry.packages.key?(name)

  def title = title_of(name)
  def title_of(other) = Brain::Extensions.registry.shown_title(other)

  # Dependents first, and it last.
  def leaving = @leaving ||= row ? row.leaving.filter_map { |member| Extension.find_by(name: member)&.then { leaving_of(it) } } : []
  def dependents = leaving.reject { it.name == name }
  # Those among them that this page does not remove.
  def strangers = dependents.reject { it.kind == "declarative" }

  def count = leaving.sum { |member| member.types.sum(&:count) }
  # Those whose records are too many for one file.
  def too_big = leaving.select { it.types.any? && Extension::Records.new(it.name).too_big? }

  def shown = Digest::SHA256.hexdigest(JSON.generate(leaving.map(&:to_h)))

  def call
    Extension::Offer.refuse_others
    judge
    @exports = Extension::Records.export(leaving.map(&:name)) if @export
    Extension.transaction do
      Extension.uncached { self.class.new(name, shown: @shown, with_dependents: @with_dependents).judge }
      refuse :removal_records if @exports.any? { |export| export.basis != Extension.uncached { Extension::Records.new(export.subject_code).basis } }
      @removed = row.remove(with_dependents: @with_dependents)
    end
  end

  # What his press is refused for.
  def judge
    refuse :removal_gone unless there?
    refuse(:removal_ships, title:) unless row.kind == "declarative"
    refuse :removal_moved unless shown == @shown
    refuse(:removal_native, title:, others: strangers.map(&:title).to_sentence) if strangers.any?
    refuse :removal_blocked, extension: name, dependents: dependents.map(&:title).to_sentence if dependents.any? && !@with_dependents
  end

  # The folders that did not leave, though they had to: the next start tries again.
  def left_there = leaving.select { it.name.in?(@removed) && it.digest && Extension::Shelf.there?(it.name) }

  private
    def row = @row ||= Extension.find_by(name:)

    def leaving_of(extension)
      Leaving.new(name: extension.name, title: title_of(extension.name), kind: extension.kind, on: extension.enabled, version: extension.version, digest: extension.content_digest,
        types: Extension::Records.new(extension.name).types, keys: extension.key? ? extension.key_hosts : [],
        skills: Brain::Extensions.registry.packages[extension.name]&.skills.to_a.map(&:name), folder: folder_of(extension))
    end

    def folder_of(extension)
      if !Extension::Shelf.there?(extension.name) then "none"
      elsif extension.content_digest.nil? then "his"
      else Extension::Shelf.digest_of(extension.name) == extension.content_digest ? "gone" : "aside"
      end
    end

    def refuse(reason, **) = raise(Brain::Extensions::Refused.new(reason, field: "name", **))
end

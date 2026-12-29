# Removing an extension that did not ship with Brain, as its dialog shows it and as his press does it (P7-06e, N-07, R14, spec/11 §5.6 and §9,
# ADR-0030 items 71 to 74): what leaves, dependents first; how many records stay, by type; what becomes of its key and of its folder. The press has
# back the fingerprint of all that (`shown`), and is refused when any of it is another by then.
#
# 1. The export of the records, when he left it marked, of each extension that leaves. One that fails removes nothing.
# 2. All is judged again inside the transaction of the rows and their events, the records exported against those that are there too.
# 3. The folders leave once that is told (Extension::Shelf.take_away), or at the next start when Brain dies first.
class Extension::Removal
  # `folder` is what becomes of it: `gone`, `aside` when it has something Brain did not put there, `his` when he put it there himself, or `none`.
  # `pages` are those that have a button of its own, and `too_big` is whether its records are too many for one file.
  Leaving = Data.define(:name, :title, :kind, :on, :version, :digest, :types, :too_big, :keys, :skills, :pages, :folder) do
    def his? = folder == "his"
  end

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
  # A native that is off says its own in its folder.
  def title_of(other)
    if Brain::Extensions.registry.manifest(other).nil? && Extension.native.exists?(name: other) then "“#{Extension::Natives.title_of(other)}”"
    else Brain::Extensions.registry.shown_title(other)
    end
  end

  # Dependents first, and it last.
  def leaving = @leaving ||= row ? row.leaving.filter_map { |member| Extension.find_by(name: member)&.then { leaving_of(it) } } : []
  def dependents = leaving.reject { it.name == name }
  # Those among them that this page does not remove.
  def strangers = dependents.reject { it.kind == "declarative" }

  def count = leaving.sum { |member| member.types.sum(&:count) }
  # Those whose records an export has, and those it cannot have.
  def exported = leaving.select { it.types.any? && !it.too_big }
  def too_big = leaving.select(&:too_big)

  # The titles of those that may need one of these, and nobody can tell.
  def unread = @unread ||= row ? row.unread.map { title_of(it.name) } : []

  # Whether the one he removes is in a folder of his, which stays and has it on the list still.
  def his? = leaving.last&.his?

  def shown = Digest::SHA256.hexdigest(JSON.generate([ leaving.map(&:to_h), unread ]))

  def call
    Extension::Offer.refuse_others("removal_owner")
    judge
    @exports = Extension::Records.export(exported.map(&:name)) if @export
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

  # Those of whose folder something is on the disk still: the next start tries again.
  def left_there = leaving.select { it.name.in?(@removed) && Extension::Shelf.left?(it.name) }

  private
    def row = @row ||= Extension.find_by(name:)

    def leaving_of(extension)
      package, records = Brain::Extensions.registry.packages[extension.name], Extension::Records.new(extension.name)
      Leaving.new(name: extension.name, title: title_of(extension.name), kind: extension.kind, on: extension.enabled, version: extension.version, digest: extension.content_digest,
        types: records.types, too_big: records.too_big?, keys: extension.key? ? extension.key_hosts : [],
        skills: package&.skills.to_a.map(&:name), pages: package&.pages.to_h.keys, folder: folder_of(extension))
    end

    def folder_of(extension)
      if !Extension::Shelf.there?(extension.name) then "none"
      elsif extension.content_digest.nil? then "his"
      else Extension::Shelf.digest_of(extension.name) == extension.content_digest ? "gone" : "aside"
      end
    end

    def refuse(reason, **) = raise(Brain::Extensions::Refused.new(reason, field: "name", **))
end

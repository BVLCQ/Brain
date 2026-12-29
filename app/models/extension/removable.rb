# Removing an extension (N-07, spec/11 §5.6): refused while installed extensions depend on it, unless the owner removes
# them with it ("remover os dois"), dependents first. The installed row goes, with its key and his yes to its network, and once that is told the folder of
# each package that was installed, loaded or not (Extension::Shelf.take_away): the extension's records stay (R14), and offering their export before
# removal is the Extensões screen's (Extension::Removal). A folder he put there himself has no fingerprint, and stays where he put it.
module Extension::Removable
  extend ActiveSupport::Concern

  included do
    acts :removed, as: :owner_act, irreversible: "the installed row goes; the extension is installed again from where it came, and its records stayed"
  end

  # The names a removal takes, dependents first and this one last.
  def leaving
    needs = self.class.all.index_with(&:needs)
    Brain::Extensions::Resolver.new(needs.values.compact).leaving_with(name, on: needs.keys.map(&:name))
  end

  # The others that are there and do not let their needs be read: nobody knows whether they depend on this one.
  def unread = self.class.where.not(id:).order(:name).select { it.needs.nil? && it.folder? }

  # What it says it needs. One that is not loaded still says it in its folder, a native that is off among them (Extension::Natives).
  def needs
    return manifest if manifest

    case kind
    when "declarative" then Extension::Shelf.manifest_of(name)
    when "native_local" then Extension::Natives.needs_of(name)
    end
  end

  def folder? = native? ? Extension::Natives.folder.find(name).present? : kind == "declarative" && Extension::Shelf.there?(name)

  # Returns the names removed, dependents first.
  def remove(with_dependents: false, prov: nil, source: nil)
    transaction do
      removal = leaving

      if (dependents = removal - [ name ]).any? && !with_dependents
        raise Brain::Extensions::Refused.new(:removal_blocked, field: "name", extension: name, dependents: dependents.to_sentence)
      end

      folders = installed(removal).select { it.kind == "declarative" && it.content_digest }.to_h { [ it.name, it.content_digest ] }
      folders.each { |folder, digest| Extension::Shelf.note_leaving(folder, digest) }
      installed(removal).each { it.uninstall(dependency: name, prov:, source:) }
      ActiveRecord.after_all_transactions_commit { folders.each { |folder, digest| Extension::Shelf.take_away(folder, digest) } }
      removal
    end
  end

  protected
    def uninstall(dependency:, prov:, source:)
      # What could still go out with it goes with it, his key before all.
      take_key(prov:, source:)
      track_event :removed, prov:, source:, particulars: { extension: name, dependency: (dependency unless dependency == name) }.compact
      destroy!
    end
end

# Removing an extension (N-07, spec/11 §5.6): refused while installed extensions depend on it, unless the owner removes
# them with it ("remover os dois"), dependents first. The installed row goes, with its key and his yes to its network, and a package's folder once that is
# told: the extension's records stay (R14), and offering their export before removal is the Extensões screen's (P7-06c).
module Extension::Removable
  extend ActiveSupport::Concern

  included do
    acts :removed, as: :owner_act, irreversible: "the installed row goes; the extension is installed again from the catalog, and its records stayed"
  end

  # Returns the names removed, dependents first.
  def remove(with_dependents: false, prov: nil, source: nil)
    transaction do
      removal = self.class.resolver.shutdown(name, on: self.class.pluck(:name))

      if (dependents = removal - [ name ]).any? && !with_dependents
        raise Brain::Extensions::Refused.new(:removal_blocked, field: "name", extension: name, dependents: dependents.to_sentence)
      end

      installed(removal).each { it.uninstall(dependency: name, prov:, source:) }
      packages = Brain::Extensions.registry.packages.keys & removal
      ActiveRecord.after_all_transactions_commit { packages.each { Extension::Shelf.take_away(it) } }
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

# An installed extension (N-01, spec/02 §7): official ones ship in the release, declarative ones come from the catalog
# or a local folder, and native local ones run in developer mode only (spec/11 §1). The row keeps what the owner set
# and what survives an update; what the extension is and registers comes from its manifest, read at every boot.
class Extension < ApplicationRecord
  include Eventable
  include Switchable, Reads, Installable, Removable, Native, Network, PhoneWay

  KINDS = %w[ official declarative native_local ].freeze

  validates :name, format: { with: Brain::Extensions::Manifest::NAME }, uniqueness: true
  validates :kind, inclusion: { in: KINDS }
  validates :version, format: { with: Brain::Extensions::Manifest::VERSION }
  validates :pinned_commit, format: { with: /\A\h{40}\z/ }, allow_nil: true
  validates :content_digest, format: { with: /\Asha256:\h{64}\z/ }, allow_nil: true
  validate :saved_state_is_a_hash

  class << self
    # How the installed extensions depend on each other (spec/11 §5): those whose manifest is loaded in this process.
    def resolver
      Brain::Extensions::Resolver.new(all.filter_map(&:manifest))
    end

    # Turns an extension on by name, as Configurações › Extensões does. An official extension ships in the release
    # (spec/11 §9), and a package waits in the data folder (§7), so the row of either, and those its chain needs, are
    # written the first time it turns on.
    # Returns the names turned on, like #turn_on.
    def turn_on(name, consent: [], skills: [], reads: nil, prov: nil, source: nil)
      transaction do
        install_chain(name.to_s)
        find_by!(name: name.to_s).turn_on(consent:, skills:, reads:, prov:, source:)
      end
    end

    private
      def install_chain(name)
        if Brain::Extensions.registry.manifest(name)
          Brain::Extensions::Resolver.new(Brain::Extensions.registry.manifests).chain(name, on: on.pluck(:name)).each do |member|
            find_or_create_by!(name: member) do |row|
              row.version = Brain::Extensions.registry.manifest(member).version
              row.assign_attributes(kind: "declarative", source: "local") if Brain::Extensions.registry.packages.key?(member)
            end
          end
        end
      end
  end

  # The manifest the loader read for this extension, or nil when it is not loaded in this process: a package that took a
  # native's name is not this one.
  def manifest
    Brain::Extensions.registry.manifest(name) unless native? && Brain::Extensions.registry.packages.key?(name)
  end

  private
    def saved_state_is_a_hash
      errors.add(:saved_state, :invalid) unless saved_state.is_a?(Hash)
    end
end

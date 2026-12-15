# An installed extension (N-01, spec/02 §7): official ones ship in the release, declarative ones come from the catalog
# or a local folder, and native local ones run in developer mode only (spec/11 §1). The row keeps what the owner set
# and what survives an update; what the extension is and registers comes from its manifest, read at every boot.
class Extension < ApplicationRecord
  include Eventable
  include Switchable, Removable

  KINDS = %w[ official declarative native_local ].freeze

  validates :name, format: { with: Brain::Extensions::Manifest::NAME }, uniqueness: true
  validates :kind, inclusion: { in: KINDS }
  validates :version, format: { with: Brain::Extensions::Manifest::VERSION }
  validates :pinned_commit, format: { with: /\A\h{40}\z/ }, allow_nil: true
  validates :content_digest, format: { with: /\Asha256:\h{64}\z/ }, allow_nil: true
  validate :saved_state_is_a_hash

  # How the installed extensions depend on each other (spec/11 §5): those whose manifest is loaded in this process.
  def self.resolver
    Brain::Extensions::Resolver.new(all.filter_map(&:manifest))
  end

  # The manifest the loader read for this extension, or nil when it is not loaded in this process.
  def manifest
    Brain::Extensions.registry.manifest(name)
  end

  private
    def saved_state_is_a_hash
      errors.add(:saved_state, :invalid) unless saved_state.is_a?(Hash)
    end
end

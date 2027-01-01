# How memory runs (spec/05 §3): the mode, a provider per slot from Brain 2's curated list (H-07, Catalog), where a
# `custom` provider is reached and its model, the model per operation, and the consent per slot. It stays in the Core
# (spec/02 §7), as the Core's router and Outbound::Policy read it; the memory provider turns it into its server's
# variables only through the Core (Memory::EnvFile).
#
# Choosing a cloud provider for a slot is the owner's consent to send it what that slot sends (P-10, amending H-06 for
# memory): Configurable records it before the choice is saved, and `consents` keeps when. The hosted decider is the
# exception: P-10 does not cover it, so it needs the owner's typed "ok" (spec/05 §3, P5-08). A slot's key is a Credential
# (ADR-0004) named by `credential_key`, bound to the vendor and host the slot had when it was given: switching the
# slot's provider, or a custom endpoint's host, clears it.
class MemorySetup < ApplicationRecord
  include Eventable
  include Configurable
  include Elsewhere

  MODES = %w[ none embed full ].freeze
  SLOTS = %w[ llm embeddings reranker decider ].freeze
  OPERATIONS = %w[ retain reflect consolidation mental_models default ].freeze

  # The modes a slot runs in: embed runs no LLM, and none runs nothing (spec/05 §3).
  SLOT_MODES = Hash.new(%w[ embed full ]).merge("llm" => %w[ full ]).freeze

  # What the setup lets leave the machine, and to where: the screen shows it before the owner saves (P-10), and
  # Privacidade lists it beside the egress register. `network` is an address of his own on another computer of his network.
  Egress = Data.define(:slot, :provider, :hosts, :network) do
    def what
      I18n.t(slot, scope: "memory_setup.sends")
    end

    def where
      network ? I18n.t("memory_setup.leaving.network", host: hosts.to_sentence) : hosts.to_sentence
    end

    # The provider by its name; an address of his own by its host.
    def called
      provider == Catalog::CUSTOM ? hosts.to_sentence : provider
    end

    def name
      network ? where : called
    end
  end

  # What runs nowhere on an Intel Mac, and why, in the one sentence every page, command and job says (P5-12): LM Studio, which
  # makes the local vectors, does not support it, nor does MLX, the local decider's.
  NOT_ON_INTEL = { "embeddings" => "memory.runtime.problems.embeddings_unsupported", "decider" => "memory.runtime.failures.decider_unsupported" }.freeze

  # A name, model or endpoint goes to a file the memory container reads, one variable per line.
  CONTROL = /[[:cntrl:]\u2028\u2029]/

  # The owner's acts on the mental models (Memory::MentalModels, P5-07): they change the memory server's derived pages,
  # not a record, so the setup that holds his switch keeps their events.
  acts :mental_models_synced, as: :owner_act, irreversible: "a deleted model takes the page the server wrote; the next sync creates it again"
  acts :mental_models_refreshed, as: :owner_act, irreversible: "the page written again replaces the one before, and what the LLM cost does not come back"

  validates :mode, inclusion: { in: MODES }
  validate :providers_by_slot, :endpoints_by_slot, :models_by_operation, :consents_by_slot, :server_consent_whole

  class << self
    # The setup in force: the saved one, or the defaults memory runs on with none saved.
    def current
      order(:id).first || new(mode: starting_mode)
    end

    # The mode before he chooses: `none` where the default one's vectors cannot be made, since a cloud is his to choose (P-10).
    def starting_mode
      unsupported("embeddings", Catalog::DEFAULTS["embeddings"]) ? "none" : Memory::DEFAULT_MODE
    end

    # Why this computer cannot run this provider of the slot, in his words, or nil.
    def unsupported(slot, provider, platform: Brain::Platform.current)
      if platform.intel_mac? && Catalog.vendor(slot, provider)&.then { it.local && it.name == "local" }
        I18n.t(NOT_ON_INTEL.fetch(slot.to_s))
      end
    end

    def credential_key(slot)
      "memory.#{slot}"
    end
  end

  def provider_of(slot)
    providers[slot.to_s].presence || Catalog::DEFAULTS[slot.to_s]
  end

  def vendor(slot)
    Catalog.vendor(slot, provider_of(slot)) if provider_of(slot)
  end

  # Where the slot's calls go: a custom provider's endpoint, or the vendor's own (nil when its SDK knows it).
  def base_url_of(slot)
    if (vendor = vendor(slot))
      vendor.custom? ? base_urls[slot.to_s] : vendor.base_url
    end
  end

  # The slot's model: the owner's, or the vendor's. The LLM's is the default operation's.
  def model_of(slot)
    if (vendor = vendor(slot))
      chosen = slot.to_s == "llm" ? models["default"] : slot_models[slot.to_s]
      chosen.presence || vendor.model
    end
  end

  def hosts_of(slot)
    if (vendor = vendor(slot))
      vendor.custom? ? [ endpoint_of(base_urls[slot.to_s])&.hostname&.downcase ].compact : vendor.hosts
    else
      []
    end
  end

  # The port they go to: the one of the owner's address, or the one `https` has.
  def port_of(slot)
    endpoint_of(base_url_of(slot))&.port || URI::HTTPS.default_port
  end

  # Whether the slot's calls leave this machine: a cloud vendor, or a custom endpoint on another host.
  def leaves_machine?(slot)
    if (vendor = vendor(slot))
      vendor.custom? ? !local_endpoint?(base_urls[slot.to_s]) : !vendor.local
    else
      false
    end
  end

  # Whether they go to another computer of his own network, not outside it.
  def on_network?(slot)
    leaves_machine?(slot) && vendor(slot).custom? && Outbound::Destination.new(endpoint_of(base_urls[slot.to_s])).private_network?
  end

  # Whether the slot is in use in this mode, or would be in another with the providers he has.
  def runs?(slot, mode: self.mode)
    runs_in_mode?(slot, mode:) && vendor(slot).present?
  end

  # Whether this mode calls the slot, with whatever provider he gives it. With the memory in another server (Elsewhere) only what Brain
  # itself asks is his to choose.
  def runs_in_mode?(slot, mode: self.mode)
    SLOT_MODES[slot.to_s].include?(mode) && (!elsewhere? || slot.to_s == "decider")
  end

  # Why memory as he chose it cannot run on this computer, or nil: vectors made here, where nothing makes them. Such a choice comes
  # with a Brain restored from another computer; it stays as it is until he makes another (Configurable).
  def unsupported(platform: Brain::Platform.current)
    self.class.unsupported("embeddings", provider_of("embeddings"), platform:) if runs?("embeddings")
  end

  def egress(mode: self.mode)
    slots = Catalog.slots.select { runs?(it, mode:) && leaves_machine?(it) }.map do |slot|
      Egress.new(slot:, provider: provider_of(slot), hosts: hosts_of(slot), network: on_network?(slot))
    end
    [ (other_server_egress if mode != "none"), *slots ].compact
  end

  # The providers the memory server itself calls with a key of his, by name, and an address of his own by its host: one that refuses
  # the key, or does not answer, may keep the server from starting (#406).
  def keyed_providers
    Memory::ServerSetup::PARTS.select { runs?(it) && vendor(it).key }.map { vendor(it).custom? ? hosts_of(it).to_sentence : provider_of(it) }.uniq
  end

  # The same in words: every sentence of a page, a notice or a job that says whether something leaves asks it (#407).
  def leaving(mode: self.mode)
    Leaving.new(self, mode:, provided: Memory.extension.present?)
  end

  # The setup as the memory provider receives it (Brain::Extensions::MemoryProvider::Setup): the slots that run in this
  # mode, and no key.
  def snapshot
    slots = Catalog.slots.select { runs?(it) }.to_h do |slot|
      [ slot, Brain::Extensions::MemoryProvider::Slot.new(provider: provider_of(slot), base_url: base_url_of(slot),
        model: model_of(slot), local: !leaves_machine?(slot)) ]
    end

    Brain::Extensions::MemoryProvider::Setup.new(mode:, slots:, models: models.compact_blank)
  end

  private
    # What Brain sends to a server that is not its own; none to one at this computer's own address.
    def other_server_egress
      destination = Outbound::Destination.new(URI(server_url)) if elsewhere?
      if destination && !destination.local?
        Egress.new(slot: SERVER, provider: Catalog::CUSTOM, hosts: [ destination.host ], network: destination.private_network?)
      end
    end

    def providers_by_slot
      if !keyed_by?(providers, SLOTS)
        errors.add(:providers, :invalid)
      elsif (slot = providers.find { |slot, name| name.present? && Catalog.vendor(slot, name).nil? }&.first)
        errors.add(:providers, :unknown, the_slot: slot_in(:the, slot))
      end
    end

    def endpoints_by_slot
      if !keyed_by?(base_urls, SLOTS) || !keyed_by?(slot_models, SLOTS - %w[ llm ]) || !texts?(slot_models)
        errors.add(:base_urls, :invalid, of_slot: "")
      elsif providers.is_a?(Hash) && models.is_a?(Hash)
        SLOTS.each { endpoint_of_slot(it) }
      end
    end

    def endpoint_of_slot(slot)
      if vendor(slot)&.custom?
        custom_endpoint(slot)
      elsif base_urls[slot].present?
        errors.add(:base_urls, :custom_only, of_slot: slot_in(:of, slot))
      end
    end

    def custom_endpoint(slot)
      if (problem = endpoint_problem(base_urls[slot]))
        errors.add(:base_urls, problem, of_slot: slot_in(:of, slot))
      end

      if model_of(slot).blank?
        errors.add(:slot_models, :custom_required, of_slot: slot_in(:of, slot))
      end
    end

    # Remote endpoints need https; plain http is fine on this machine (the container's name for it included) and on a
    # private local network (spec/05 §3). No user or password rides in the address.
    def endpoint_problem(url)
      if url.blank?
        :custom_required
      elsif !url.is_a?(String) || url.match?(CONTROL) || (uri = endpoint_of(url)).nil? || uri.userinfo
        :invalid
      elsif !(local_endpoint?(url) || Outbound::Destination.new(uri).transport_allowed?)
        :https_required
      end
    end

    def endpoint_of(url)
      uri = URI.parse(url.to_s)
      uri if uri.is_a?(URI::HTTP) && uri.host.present?
    rescue URI::InvalidURIError
      nil
    end

    def local_endpoint?(url)
      if (uri = endpoint_of(url))
        uri.host.downcase == Catalog::HOST_LOOPBACK || Outbound::Destination.new(uri).local?
      else
        false
      end
    end

    def models_by_operation
      errors.add(:models, :invalid) unless keyed_by?(models, OPERATIONS) && texts?(models)
    end

    def consents_by_slot
      errors.add(:consents, :invalid) unless keyed_by?(consents, [ *SLOTS, SERVER ])
    end

    def keyed_by?(value, keys)
      value.is_a?(Hash) && (value.keys - keys).none?
    end

    def texts?(value)
      value.values.all? { it.nil? || (it.is_a?(String) && !it.match?(CONTROL)) }
    end

    # A slot's name inside a sentence: "o modelo de IA", "do modelo de IA".
    def slot_in(form, slot)
      I18n.t(slot, scope: "memory_setup.slots_#{form}")
    end
end

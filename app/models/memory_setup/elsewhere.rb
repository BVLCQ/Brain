# Memory in a server that is not Brain's (P5-14, P-25, P-30; spec/05 §1b): one he, or somebody else, runs outside this computer. The
# address is kept inside his consent, so there is never one without the other: when he said yes, where to, the bank Brain keeps there, and
# the mode this computer had, which waits for the way back. The key is a Credential, as a slot's is.
#
# While it is there, Brain sends each text whole and each question, and nothing of the LLM or the vectors is Brain's to choose: `mode` is
# embed, and no slot runs but the decider, which Brain itself asks.
#
# Memory::OtherServer tests an address, and moves the memory there and back; what is here only writes it.
module MemorySetup::Elsewhere
  extend ActiveSupport::Concern

  # Its name among the consents and the keys. It is no slot.
  SERVER = "server"
  PARTS = %w[ at url bank here ].freeze

  included do
    acts :server_chosen, as: :owner_act, irreversible: "what went to that server stays there; going back to this computer's stops it"
    acts :server_left, as: :owner_act, irreversible: "the other server's key is cleared, so using it again takes the key, a test and his yes"
  end

  class_methods do
    def server_key = Credential.find_by(key: credential_key(MemorySetup::Elsewhere::SERVER))&.value

    # A saved setup's attributes, with the memory on this computer: what a restore keeps when no Brain here says otherwise.
    def at_home(attributes)
      consents = attributes["consents"]
      return attributes unless consents.is_a?(Hash) && consents.key?(MemorySetup::Elsewhere::SERVER)

      attributes.merge("consents" => consents.except(MemorySetup::Elsewhere::SERVER), **here_of(consents[MemorySetup::Elsewhere::SERVER]))
    end

    def here_of(there)
      here = there.is_a?(Hash) ? there["here"].to_h : {}
      { "mode" => here["mode"].presence_in(MemorySetup::MODES) || "none", "mental_models" => here["mental_models"] == true }
    end
  end

  def elsewhere? = there.present?

  def server_url = there&.fetch("url")

  def server_bank = there&.fetch("bank")

  def server_host = (Outbound::Destination.new(URI(server_url)).host if elsewhere?)

  # The mode this computer goes back to.
  def mode_here = elsewhere? ? self.class.here_of(there)["mode"] : mode

  # Whether a call to this address is one to that server: the same scheme, host and port, under its path.
  def server_at?(url) = elsewhere? && Memory::OtherServer.under?(url, server_url)

  # What identifies the server in force, for whoever judges that nobody changed it meanwhile.
  def server_in_force = there&.values_at("at", "url", "bank")

  # `key` nil leaves the server with none. The block runs in the same transaction: the account of what the server holds changes with it.
  def move_to(url:, bank:, key:)
    refuse_unless_in_person(:server_chosen)
    destination = Outbound::Destination.new(URI(url))

    transaction do
      here = elsewhere? ? there["here"] : { "mode" => mode, "mental_models" => mental_models }
      before = server_host
      update!(mode: "embed", mental_models: false, consents: consents.merge(SERVER => { "at" => Current.time.iso8601, "url" => url, "bank" => bank, "here" => here }))
      keep_server_key(key)
      track_event :server_chosen, particulars: { host: destination.host, before:, bank:, network: destination.private_network?, here: destination.local?,
        plain: destination.uri.scheme == "http", key: key.present? }
      yield
    end
  end

  # Back to this computer's, in the mode it had, or off.
  def leave_server(mode: nil)
    Autonomy::Policy.authorize("owner_act", action: "memory_setup_server_left")

    transaction do
      host, bank = server_host, server_bank
      here = self.class.here_of(there)
      here = { "mode" => mode, "mental_models" => false } if mode
      update!(here.merge("consents" => consents.except(SERVER)))
      keep_server_key(nil)
      track_event :server_left, particulars: { host:, bank:, mode: self.mode }
      yield
    end
  end

  def refuse_unless_in_person(verb)
    raise Brain::Error::ForbiddenPresence, I18n.t("memory.other_server.refusals.in_person") unless Current.voice == "owner"

    Autonomy::Policy.authorize("owner_act", action: "memory_setup_#{verb}")
  end

  private
    def there = consents.is_a?(Hash) && consents[SERVER].is_a?(Hash) ? consents[SERVER] : nil

    def keep_server_key(key)
      credential = Credential.find_or_initialize_by(key: self.class.credential_key(SERVER))
      key.present? ? credential.update!(value: key) : (credential.destroy! if credential.persisted?)
    end

    # One that is not whole is no consent: a setup made by hand, or by another Brain.
    def server_consent_whole
      return unless consents.is_a?(Hash) && consents.key?(SERVER)

      whole = there.is_a?(Hash) && (there.keys - PARTS).none? && there.values_at("at", "url", "bank").all? { it.is_a?(String) && it.present? } &&
        Memory::OtherServer.problem_of(there["url"]).nil? && Memory::OtherServer::BANK.match?(there["bank"])
      errors.add(:consents, :invalid) unless whole
    end
end

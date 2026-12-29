# An extension's own way out (R4, R8, J-07, ADR-0030 items 30 to 33): the `https` hosts its manifest declares in `egress`, his
# typed yes to them, and the one key he may give it, for the host `credential` names.
#
# His yes is an event that keeps the fingerprint of the declaration he read: a host more or a host less, another host for the key
# or another extension under the name, and it is no yes any more. It opens nothing while the extension is off, and leaves with it
# when it is removed. The key is a Credential named by the extension and the host, so for another host there is none; he alone
# pastes it, nobody reads it back, and Brain puts it in the one request that goes to that host (Brain::Extensions.request).
module Extension::Network
  extend ActiveSupport::Concern

  YES = "extension_egress_allowed"
  SAID = [ YES, "extension_egress_closed" ].freeze
  # How a request asks for the key.
  SECRET = "own"
  # What a header can carry, with nothing in it that is not seen.
  SECRET_SHAPE = /\A[\x21-\x7e]{1,4000}\z/

  included do
    acts :egress_allowed, as: :owner_act, withdraws: true, undo: ->(_event, prov: nil, source: nil, **) { close_network(prov:, source:) }
    acts :egress_closed, as: :fact, irreversible: "he types his yes again, to the hosts as they are then"
    acts :credential_set, as: :owner_act, irreversible: "the key before it is gone, and none is ever shown"
    acts :credential_cleared, as: :fact, irreversible: "the key is gone: he pastes it again"
  end

  class_methods do
    # The keys no declaration asks for any more: of a host that changed since, or of none. What a start does, as a package is read at one.
    def clear_stray_keys
      Current.set(presence: "system") { Extension.find_each(&:clear_stray_keys) }
    end
  end

  # What he says yes to; nil when it asks for no host.
  def network
    declared_network(manifest.egress, manifest.credential) if manifest
  end

  def network_fingerprint = network && Approval.digest(network)
  def network_allowed? = network_fingerprint.present? && network_fingerprint == network_yes

  # Whether his yes is to other hosts, or to a key for another, than these.
  def network_ends_with?(hosts, credential) = network_yes.present? && network_yes != declared_network(hosts, credential)&.then { Approval.digest(it) }

  # What another version's declaration does to what he gave: a yes to another one ends here, by an event, so it does not count again when a
  # later version goes back to the hosts it was for; and the key of a host that is not asked for goes.
  def settle_network(prov: nil, source: nil)
    close_network(prov:, source:) if manifest && network_ends_with?(manifest.egress, manifest.credential)
    clear_stray_keys
  end

  # Where his yes stands; nil with no host asked for. `changed`: it was to another declaration than today's. With no manifest to read
  # (a native that is off, a package left out of this start) nothing opens, and what he gave still stands: `kept`, his yes, which
  # holds again once the same declaration is back; `key_left`, the key alone.
  def network_state
    if network then network_allowed? ? "allowed" : network_yes ? "changed" : "asked"
    elsif manifest.nil? then last_said.first == YES ? "kept" : ("key_left" if own_keys.exists?)
    end
  end

  # The hosts it declares, or those of the yes that is kept.
  def network_hosts
    return network[:hosts] if network

    action, particulars = last_said
    action == YES && particulars.is_a?(Hash) ? Array(particulars["hosts"]).grep(String) : []
  end

  # What is given needs the declaration there to be read; what is taken back does not.
  def refuse_unloaded = (refuse_network :network_not_loaded unless manifest)

  # Only he, in his own session, once he typed it (the gate's), and not by an agent with his words: a skill of the package may be
  # what asks the agent.
  def allow_network
    refuse_others
    refuse_unloaded
    refuse_network :network_undeclared unless network

    unless network_allowed?
      transaction do
        track_event :egress_allowed, particulars: { extension: name, hosts: network[:hosts], credential: network[:credential], declaration: network_fingerprint }.compact
        clear_stray_keys
      end
    end
  end

  # The safe side: whoever is present may.
  def close_network(prov: nil, source: nil)
    transaction { track_event :egress_closed, prov:, source:, particulars: { extension: name } if last_said.first == YES }
  end

  # Kept for the declared host alone, once he said yes to it. A refusal never says what he pasted.
  def give_key(secret)
    refuse_others
    refuse_unloaded
    refuse_network :credential_undeclared unless key_host
    refuse_network :credential_closed unless network_allowed?
    secret = secret.to_s.strip
    refuse_network :credential_shape, field: "secret" unless SECRET_SHAPE.match?(secret)

    transaction do
      clear_stray_keys
      Credential.find_or_initialize_by(key: key_name).update!(value: secret)
      track_event :credential_set, particulars: { extension: name, host: key_host }
    end
  end

  def take_key(prov: nil, source: nil) = forget(own_keys, prov:, source:)

  def key_host = manifest&.credential
  def key? = manifest ? key_host.present? && own_keys.exists?(key: key_name) : own_keys.exists?
  # The host its key is for, as declared, or as kept while there is no declaration to read.
  def key_hosts = manifest ? [ key_host ].compact : own_keys.order(:key).pluck(:key).map { it.delete_prefix(key_prefix) }
  # Read by Brain::Extensions.request alone, on its way into the header.
  def key_value = (Credential.find_by(key: key_name)&.value if key_host)

  # A package that is not there to be read has said nothing: its key waits for it.
  def clear_stray_keys
    forget(own_keys.where.not(key: key_host ? key_name : "")) if manifest
  end

  # As a restore is to leave it (Backup::Restore::Closing), the system's own step: closed, or as it was, and with the keys of the
  # Brain that left, as they are stored. It never opens one.
  def keep_network(on:, keys:, source:)
    raise Brain::Error::ForbiddenPresence, I18n.t("autonomy.refusals.nobody", action: "extension_egress_allowed") unless Current.voice == "system"

    transaction do
      close_network(source:) unless on
      own_keys.delete_all
      Credential.insert_stored(keys.select { |key, _| key.start_with?(key_prefix) })
    end
  end

  private
    def declared_network(hosts, credential) = ({ extension: name, origin: kind, hosts: hosts.sort, credential: } if hosts.present?)

    def own_keys = Credential.of_extension(name)
    def key_prefix = "extension.#{name}."
    def key_name = "#{key_prefix}#{key_host}"

    def last_said = Array(events.where(action: SAID).order(id: :desc).pick(:action, :particulars))

    # The fingerprint of the last yes nothing took back; nil too for one that cannot be read, which is still there to close.
    def network_yes
      action, particulars = last_said
      particulars["declaration"] if action == YES && particulars.is_a?(Hash)
    end

    def forget(keys, prov: nil, source: nil)
      transaction do
        keys.each do |credential|
          credential.destroy!
          track_event :credential_cleared, prov:, source:, particulars: { extension: name, host: credential.key.delete_prefix(key_prefix) }
        end
      end
    end

    def refuse_others
      return if Current.voice == "owner" && Current.via == "ui" && Current.undoing.nil?

      raise Brain::Error::ForbiddenPresence, I18n.t("extensions.refusals.network_owner", extension: name)
    end

    def refuse_network(reason, field: "extension") = raise(Brain::Extensions::Refused.new(reason, field:, extension: name))
end

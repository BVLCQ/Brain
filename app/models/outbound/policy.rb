# Whether the current settings let a purpose leave the machine (spec/01 §7, H-06, J-07), read afresh for each call,
# before any byte goes. A `local` destination is always allowed: nothing leaves. A `remote` one needs `https` (or a
# private local network) and a setting that opens its purpose:
#
# - a memory slot: memory on (`embed` or `full`), the owner's consent for that slot, and a host of the provider he
#   chose for it. Choosing a cloud provider is the consent, with nothing to type (P-10, amending H-06 for memory):
#   MemorySetup records it before the choice is saved, and a slot that turns local loses it. The LLM slot needs `full`
#   mode, as `embed` runs no LLM (spec/05 §3); memory `none` sends nothing out. The decider's consent is the owner's
#   typed "ok" to its hosted provider (P5-08, spec/05 §3: P-10 does not cover it), and the decider speaks `https`
#   only, a local network included; a local decider on this machine is loopback, which always goes;
# - the models catalog: memory on, and the hosts of the slots that are open;
# - `memory.server` (P5-14, P-25): only the server that is not Brain's he said yes to, while memory is there, at the very scheme, host and
#   port he gave (MemorySetup::Elsewhere). With none, it is Brain's own, on loopback, and no other host is reached in any mode, whatever
#   the other consents. A sync or a rebuild that he stopped, or whose server is no longer the one in force, sends nothing more, to this
#   computer's either (Memory::Sync::Errand);
# - `memory.server_test`: the address he is trying, only while the test he pressed is at work (Memory::OtherServer.trying?), this
#   machine included. It carries no text of his;
#
# - `update.check` and `update.download` (P8-05): the release feed's host, and GitHub's asset hosts when the feed is GitHub's
#   (Update::Source.hosts), over `https`; loopback only when the feed itself is there, host and port (a fixture server). There is no setting: the daily check is part of Brain (B-08), it
#   sends nothing of the owner's, and applying what it found is the owner's act (Update::Apply);
#
# - `install.runtime` (P5-01): the memory runtime's pinned installers (Memory::Runtime::Installer), their own hosts only,
#   over `https` only. There is no setting: the owner starts the install, an owner act (B-04), and each file is checked
#   against its pin before anything runs it; no redirect reaches any other host;
#
# - `extension.<name>` (P7-03b, R4): the extension on, the owner's typed yes to its declaration as it is now, and a host that
#   declaration has, over `https` on its own port. This machine is no way round it. What the name leads to is judged after
#   (Outbound::Address);
#
# - `extensions.catalog` (P7-05, R15): the public catalog's one host (Extension::Catalog::Source), over `https`, or on this machine at the
#   very port a test catalog is at, and only while an extension that is not Brain's is switched on, or was turned off by its list. With none, nothing leaves (R4)
#   but by his own press in the store (P7-06);
#
# - `extensions.package` (P7-06, R2): the files of a package he is installing, from the repository's own host (Extension::Commit::HOSTS), over
#   `https` on its own port, and only in his voice: no agent, routine or schedule has one. This machine is no way round it;
#
# - `extensions.repository` (P7-06b): a Git repository whose address he typed (Extension::Offer::Repository), whatever its host, over `https`
#   on its own port, and only by himself, on the page. It is a purpose of its own so that the catalog's stays with its one host. What
#   the name leads to is judged after (Outbound::Address), as an extension's is.
#
# Any other purpose stays closed until the task that builds its flow adds its rule here.
class Outbound::Policy
  MEMORY_SLOTS = {
    "memory.llm" => "llm", "memory.embeddings" => "embeddings", "memory.reranker" => "reranker",
    "memory.decider" => "decider"
  }.freeze

  # Those that go to a provider he chose for the memory, which only the extension that gives it may use (Brain::Extensions.request).
  TO_PROVIDERS = [ *MEMORY_SLOTS.keys, "memory.models_catalog" ].freeze

  UPDATES = %w[ update.check update.download ].freeze

  INSTALLS = %w[ install.runtime ].freeze

  CATALOG, PACKAGE, REPOSITORY = "extensions.catalog", "extensions.package", "extensions.repository"

  # Purposes let through by the port too, and not by the host alone.
  PORT_TOO = [ CATALOG, PACKAGE ].freeze

  SERVER, SERVER_TEST = "memory.server", "memory.server_test"

  # Purposes that leave the machine over `https` only, even to a private local network.
  HTTPS_ONLY = ([ "memory.decider", CATALOG, PACKAGE, REPOSITORY ] + UPDATES + INSTALLS).freeze

  # Nil when the call may go; otherwise the reason it may not (a key of outbound.refusals). The demo makes none, to this machine
  # either: the owner's memory server and LM Studio answer there.
  def refusal_for(purpose, destination)
    if Rails.configuration.x.demo
      :demo
    elsif purpose == SERVER && Memory::Sync::Errand.over?
      :errand_over
    elsif Outbound::EXTENSION_PURPOSE.match?(purpose)
      extension_refusal(purpose, destination)
    elsif destination.local? && [ *INSTALLS, PACKAGE, REPOSITORY ].include?(purpose)
      # An installer never comes from this machine, nor does a package's download: a redirect to loopback is refused.
      :purpose_off
    elsif destination.local? && UPDATES.include?(purpose)
      # Loopback is not a way round the feed: only the feed itself may be there, so a redirect cannot reach Brain's other services.
      Update::Source.feed_on_loopback?(destination.uri) ? nil : :purpose_off
    elsif destination.local? && purpose == CATALOG
      allows?(purpose) && chosen_host?(purpose, destination) ? nil : :purpose_off
    elsif purpose == SERVER_TEST && !Memory::OtherServer.trying?(destination.uri)
      :purpose_off
    elsif destination.local?
      nil
    elsif !destination.transport_allowed? || (HTTPS_ONLY.include?(purpose) && destination.uri.scheme != "https")
      :https_required
    elsif allows?(purpose) && chosen_host?(purpose, destination)
      nil
    else
      :purpose_off
    end
  end

  def allows?(purpose)
    case purpose
    when SERVER then memory_setup.elsewhere? && memory_setup.mode != "none"
    when SERVER_TEST then Memory::OtherServer.trial.present?
    when *MEMORY_SLOTS.keys then slot_open?(MEMORY_SLOTS.fetch(purpose))
    when "memory.models_catalog" then MEMORY_SLOTS.values.any? { slot_open?(it) }
    when *UPDATES, *INSTALLS then true
    when CATALOG then Extension::Catalog.wanted? || Current.voice == "owner"
    when PACKAGE then Current.voice == "owner"
    when REPOSITORY then Current.voice == "owner" && Current.via == "ui"
    else false
    end
  end

  # The addresses the settings name for a purpose, open or not: what Outbound::Reach asks `refusal_for` about.
  def addresses_of(purpose)
    case purpose
    when CATALOG then [ URI(Extension::Catalog::Source.url) ]
    when SERVER then [ memory_setup.server_url ].compact.map { URI(it) }
    when REPOSITORY then [ Outbound::Reach::SOMEWHERE ]
    when *UPDATES then [ URI(Update::Source.url), *https(hosts_of(purpose)) ]
    else https(hosts_of(purpose))
    end
  rescue URI::Error
    []
  end

  private
    def hosts_of(purpose)
      case purpose
      when *MEMORY_SLOTS.keys then memory_setup.hosts_of(MEMORY_SLOTS.fetch(purpose))
      when "memory.models_catalog" then MEMORY_SLOTS.values.select { slot_open?(it) }.flat_map { memory_setup.hosts_of(it) }
      when *UPDATES then Update::Source.hosts
      when *INSTALLS then Memory::Runtime::Installer.hosts
      when PACKAGE then Extension::Commit::HOSTS
      when Outbound::EXTENSION_PURPOSE then Extension.on.find_by(name: purpose.delete_prefix("extension."))&.network.to_h[:hosts].to_a
      else []
      end
    end

    # `hostname=` puts the brackets an IPv6 address needs.
    def https(hosts) = hosts.uniq.map { |host| URI("https://host/").tap { it.hostname = host } }

    def extension_refusal(purpose, destination)
      extension = Extension.on.find_by(name: purpose.delete_prefix("extension."))
      network = extension&.network

      if network.nil? then :purpose_off
      elsif destination.uri.scheme != "https" || destination.uri.port != URI::HTTPS.default_port then :https_alone
      elsif network[:hosts].exclude?(destination.host) then :host_undeclared
      elsif !extension.network_allowed? then extension.native? ? :native_unasked : :network_unasked
      end
    end

    def slot_open?(slot)
      memory_setup.runs_in_mode?(slot) && memory_setup.consents[slot].present?
    end

    # A purpose goes only to `addresses_of`, which is what Privacidade draws, so no host is let through here that is not on that page; a
    # memory slot's is the provider he chose for it. The one address nobody can list is the one he types himself.
    def chosen_host?(purpose, destination)
      if purpose == REPOSITORY
        Brain::Extensions::Manifest::HOST.match?(destination.host) && destination.uri.port == URI::HTTPS.default_port
      elsif purpose == SERVER then memory_setup.server_at?(destination.uri)
      elsif purpose == SERVER_TEST then Memory::OtherServer.trying?(destination.uri)
      else
        addresses_of(purpose).any? { it.hostname.to_s.downcase == destination.host && (PORT_TOO.exclude?(purpose) || it.port == destination.uri.port) }
      end
    end

    # With no setup saved, memory runs in its default mode (embed), as Memory::Router reads it.
    def memory_setup
      @memory_setup ||= MemorySetup.current
    end
end

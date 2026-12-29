# Privacidade as the owner's pick B of `cfg-privacidade` draws it ("Fica aqui · Sai daqui"): each place Brain may send something to
# now, on the side of this machine it is on, with what goes, who opened it and how many calls went in 30 days; then the yeses he gave,
# and the extensions with a network of their own. Brain's own calls are the policy's (Outbound::Reach); the doors the agent carries and
# the folders a cloud service syncs are read from their own settings, for no call of Brain's takes those out.
class Configurations::Privacy
  # `hosts` are the policy's; `where` is a place with no host of Brain's: what the agent reaches, or a folder of his, by its name (`folder`).
  Place = Data.define(:key, :name, :goes, :by, :purposes, :hosts, :where, :folder, :count, :theirs) do
    def initialize(key:, name:, goes:, by:, purposes: [], hosts: [], where: nil, folder: nil, count: nil, theirs: false) = super
  end
  Consent = Data.define(:what, :how, :at, :page, :theirs)
  Network = Data.define(:name, :title, :state, :hosts, :official)

  SINCE = 30.days
  # The place each purpose of the Core's is said as; a memory slot, an extension and a door are said by their own names.
  PLACES = { "update.check" => "updates", "update.download" => "updates", "install.runtime" => "installers", "extensions.catalog" => "catalog",
    "extensions.package" => "package", "extensions.repository" => "repository", "memory.models_catalog" => "models" }.freeze

  def initialize(reach: Outbound::Reach.new, setup: MemorySetup.current)
    @reach, @setup = reach, setup
  end

  def left = calls("remote").values.sum
  def stayed = calls("local").values.sum

  def outside
    @outside ||= grouped(@reach.outside, "remote") + doors.map { door_place(it) } + folders.select(&:first).map(&:last)
  end

  # What answers on this machine is said once, whatever it is for.
  def here
    @here ||= [ (computer_place if @reach.here.any?), *folders.reject(&:first).map(&:last) ].compact
  end

  def consents
    @consents ||= [ *door_consents, *memory_consents, *network_consents, *standing_consents ].sort_by { it.at || Time.at(0) }.reverse
  end

  def networks
    @networks ||= Extension.on.order(:name).filter_map do |extension|
      state = extension.network_state
      Network.new(name: extension.name, title: Extension::Natives.title_of(extension.name), state:, hosts: extension.network_hosts, official: extension.kind == "official") if state
    end
  end

  # How many extensions that are off ask for hosts: nothing goes to those, and the list above has none.
  def networks_off
    on = Extension.on.pluck(:name)
    Brain::Extensions.registry.manifests.count { it.egress.any? && on.exclude?(it.name) }
  end

  private
    def calls(classification)
      @calls ||= EgressEntry.allowed.where(created_at: SINCE.ago..).group(:classification, :purpose).count
      @calls.filter_map { |(side, purpose), count| [ purpose, count ] if side == classification }.to_h
    end

    def grouped(ways, classification)
      ways.group_by { PLACES.fetch(it.purpose, it.purpose) }.map do |key, group|
        purposes = group.map(&:purpose)
        Place.new(key:, purposes:, hosts: group.flat_map(&:hosts).uniq, count: calls(classification).values_at(*purposes).compact.sum, **words_of(key))
      end
    end

    def words_of(key)
      if (slot = Outbound::Policy::MEMORY_SLOTS[key])
        { name: say("purposes.#{key}").upcase_first, goes: say("places.memory.goes", what: I18n.t(slot, scope: "memory_setup.sends")), by: memory_by(slot) }
      elsif Outbound::EXTENSION_PURPOSE.match?(key)
        { name: Extension::Natives.title_of(key.delete_prefix("extension.")), goes: say("places.extension.goes"), by: say("places.extension.by"), theirs: true }
      else
        { name: say("places.#{key}.name"), goes: say("places.#{key}.goes"), by: say("places.#{key}.by") }
      end
    end

    # The policy opens a slot by his choice alone: with the extension off nothing uses it, and this says so.
    def memory_by(slot) = say("places.memory.#{Memory.extension ? (slot == "decider" ? "decider" : "by") : "unused"}")

    def computer_place
      Place.new(key: "computer", purposes: @reach.here.map(&:purpose), hosts: @reach.here.flat_map(&:hosts).uniq, count: stayed, **words_of("computer"))
    end

    # The doors a run of the agent goes out by, now.
    def doors = @doors ||= DoorSetting.listed.select { it.open? && it.services.any? }

    def door_place(door)
      Place.new(key: "door.#{door.door}", name: door.title, goes: door.purpose, by: say("places.door.by"), where: door.route,
        count: calls("remote").fetch("door.#{door.door}", 0))
    end

    # Each folder of his that Brain writes to, with the service that takes it out, if Brain knows one: Brain's own exports folder, the
    # one a goal has of its own, and the copies'.
    def folders
      @folders ||= [ [ "exports", Export::Folder.at(Export::Defaults.current.folder), nil ], [ "backup", Backup::Folder.current, nil ],
        *Goal.where.not(export_folder: [ nil, "" ]).order(:code).map { [ "goal", Export::Folder.at(it.export_folder), it.code ] } ].map do |key, folder, code|
        service = folder.synced
        [ service, Place.new(key: "folder.#{[ key, code ].compact.join(".")}", name: say("places.#{key}.name", code:), goes: say("places.#{key}.goes"),
          by: service ? say("places.folder.synced", service:) : say("places.folder.#{folder.default? ? "own" : "his"}"),
          folder: (folder.path.basename.to_s.scrub unless folder.default?)) ]
      end
    end

    def door_consents
      on = DoorSetting.listed.select { it.enabled && it.consented? && it.persisted? }
      given = Event.where(action: "door_setting_enabled", eventable_type: "DoorSetting", eventable_id: on.map(&:id)).group(:eventable_id).maximum(:created_at)
      on.map { Consent.new(what: it.title, how: say("consents.door"), at: given[it.id], page: [ :doors, it.door ], theirs: false) }
    end

    def memory_consents
      @setup.consents.compact_blank.map do |slot, at|
        Consent.new(what: say("purposes.memory.#{slot}").upcase_first, how: say("consents.#{slot == "decider" ? "typed" : "memory"}"), at: Time.zone.parse(at.to_s), page: [ :memory ], theirs: false)
      end
    end

    def network_consents
      networks.select { it.state.in?(%w[ allowed kept ]) }.map do |network|
        at = Event.where(action: Extension::Network::YES, eventable_type: "Extension", eventable_id: Extension.find_by(name: network.name)&.id).maximum(:created_at)
        Consent.new(what: network.title, how: say("consents.network"), at:, page: [ :network, network.name ], theirs: !network.official)
      end
    end

    def standing_consents
      DoorSetting.listed.filter_map do |door|
        yes = Doors::Folder::StandingYes.of(door) if door.persisted? && door.one_yes?
        Consent.new(what: door.title, how: say("consents.standing"), at: yes.approval.created_at, page: [ :door, door.door ], theirs: false) if yes&.in_force?
      end
    end

    def say(key, **) = I18n.t(key, scope: "configurations.privacy.show", **)
end

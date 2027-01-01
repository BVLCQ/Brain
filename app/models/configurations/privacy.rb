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
  # Whether a phone of his opened a page in that time: no register counts it, and the sentence above the page says so.
  def phones_read? = Device.where.not(status: "pareando").where(last_used_at: SINCE.ago..).exists?
  def stayed = calls("local").values.sum

  def outside
    @outside ||= grouped(@reach.outside, "remote") + doors.map { door_place(it) } + [ phones_place ].compact + folders_that(:synced)
  end

  # The folders nobody can tell of: on neither side, and said before both.
  def unsure = folders_that(:unknown)

  # What answers on this machine is said once, whatever it is for.
  def here
    @here ||= [ (computer_place if @reach.here.any?), *folders_that(:own) ].compact
  end

  def consents
    @consents ||= [ *door_consents, *memory_consents, *network_consents, *phone_consents, *standing_consents ].sort_by { it.at || Time.at(0) }.reverse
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
      if key == Outbound::Policy::SERVER
        { name: say("places.memory.server.name"), goes: say("places.memory.server.goes"), by: say(Memory.extension ? "places.memory.server.by" : "places.memory.unused") }
      elsif (slot = Outbound::Policy::MEMORY_SLOTS[key])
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

    # His phones, while they may come in: the pages they open go to them, and no register counts those.
    def phones_place
      way = Phone::Way.open or return
      return if (count = phones.size).zero?

      Place.new(key: "phones", name: say("places.phones.name"), goes: say("places.phones.goes"), by: say("places.phones.by", title: Extension::Natives.title_of(way.extension)),
        where: say("places.phones.who", count:))
    end

    def phones = @phones ||= Device.listed.select(&:let_in?)

    def folders_that(whereabouts) = folders.filter_map { |place, said| said if place == whereabouts }

    # Each folder that Brain writes to for him, with what it knows of where that is (LocalFolder#whereabouts): the exports', the one a
    # goal has of its own, and the copies'.
    def folders
      @folders ||= [ [ "exports", Export::Folder.at(Export::Defaults.current.folder), nil ], [ "backup", Backup::Folder.current, nil ],
        *Goal.where.not(export_folder: [ nil, "" ]).order(:code).map { [ "goal", Export::Folder.at(it.export_folder), it.code ] } ].map do |key, folder, code|
        whereabouts = folder.whereabouts
        [ whereabouts, Place.new(key: "folder.#{[ key, code ].compact.join(".")}", name: say("places.#{key}.name", code:), goes: say("places.#{key}.goes"),
          by: whereabouts == :synced ? say("places.folder.synced", service: folder.synced) : say("places.folder.#{folder.default? ? "own" : "his"}"),
          folder: (folder.path.basename.to_s.scrub unless folder.default?)) ]
      end
    end

    # Those of the doors that are listed, and those kept by an extension that is off, which hold again with it (O-07). Its door is not on
    # Portas; and of one whose code is not loaded, a native that is off or one that is gone, nobody here knows the door's name.
    # A yes to a door that is no more holds nothing, and is none.
    def door_consents
      listed = DoorSetting.listed.map(&:door)
      given = DoorSetting.where(enabled: true).order(:door).reject { DoorSetting.retired?(it.door) }.select { listed.include?(it.door) || it.extension ? it.consented? : it.declaration_fingerprint.present? && it.declaration_fingerprint != DoorSetting::LEFT_BEHIND }
      dates = Event.where(action: "door_setting_enabled", eventable: given).group(:eventable_id).maximum(:created_at)
      given.map do |door|
        on = listed.include?(door.door)
        Consent.new(what: door.title.upcase_first, how: how("door", on:, off: door.extension ? "off" : "away"), at: dates[door.id], page: [ on ? :doors : :extensions, door.door ], theirs: false)
      end
    end

    def memory_consents
      @setup.consents.compact_blank.map do |slot, at|
        next other_server_consent(at) if slot == MemorySetup::SERVER

        Consent.new(what: say("purposes.memory.#{slot}").upcase_first, how: how(slot == "decider" ? "typed" : "memory", on: Memory.extension), at: moment(at), page: [ :memory ], theirs: false)
      end
    end

    def other_server_consent(given)
      Consent.new(what: say("places.memory.server.name"), how: say("consents.memory_server", host: @setup.server_host), at: moment(given["at"]), page: [ :memory ], theirs: false)
    end

    def network_consents
      Extension.order(:name).select { it.network_state.in?(%w[ allowed kept ]) }.map do |extension|
        at = Event.where(action: Extension::Network::YES, eventable: extension).maximum(:created_at)
        Consent.new(what: Extension::Natives.title_of(extension.name), how: how("network", on: extension.enabled), at:, page: [ :network, extension.name ], theirs: extension.kind != "official")
      end
    end

    def phone_consents
      phones.map { |phone| Consent.new(what: phone.name, how: [ say("consents.phone"), (say("consents.phone_closed") unless Phone::Way.open) ].compact.join(" · "), at: phone.created_at, page: [ :phones, phone.id ], theirs: false) }
    end

    def standing_consents
      DoorSetting.listed.filter_map do |door|
        yes = Doors::Folder::StandingYes.of(door) if door.persisted? && door.one_yes?
        Consent.new(what: door.title, how: say("consents.standing"), at: yes.approval.created_at, page: [ :door, door.door ], theirs: false) if yes&.in_force?
      end
    end

    def how(key, on:, off: "off") = [ say("consents.#{key}"), (say("consents.#{off}") unless on) ].compact.join(" · ")

    # When a consent of memory's was given, or nil: a restored or hand-made setup may hold anything.
    def moment(text)
      Time.zone.parse(text.to_s)
    rescue ArgumentError
      nil
    end

    def say(key, **) = I18n.t(key, scope: "configurations.privacy.show", **)
end

# The one address the owner's phone reaches this Brain by (N-14, ADR-0035 items 1, 4 and 11), which the extension of a `phone_way`
# gives and takes back. The Core keeps it, and the phone's door answers nothing while there is none.
#
# It is a file of the data folder, the owner's alone, and no row: so no copy he restores, and no import, opens the door. It holds
# only for the port it was turned on with, since an address that sends its traffic elsewhere reaches a program that is not Brain.
#
# The file's name says where the way stands: `phone-way.json` is open, and `phone-way-leaving-<extension>.json` is a door that is
# closed with an address that may still be on at the extension. One rename takes it from one to the other, so a cut anywhere leaves the
# door closed and the address remembered, and the next start asks for it again (`settle`).
class Phone::Way
  FILE_NAME = "phone-way.json"
  LEAVING = "phone-way-leaving-"
  # One `https` name in lower case, with a port when it is not 443, and nothing after it.
  ADDRESS = %r{\Ahttps://(?<host>(?=.{1,253}(?::|/?\z))[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+)(:(?<port>[1-9]\d{1,4}))?/?\z}

  attr_reader :extension, :host, :port, :door

  class << self
    # The way that is on now, or nil: the file says so, its extension is on, and its traffic comes to the port Puma listens on.
    def open
      kept if kept&.standing?
    end

    # Turns the way of the extension `name` on, and any other off first. His act in person: no agent, relaying him or not, and no
    # phone opens the door. The extension is asked again how it stands (Phone::Look), so what the page showed a while ago opens nothing:
    # a problem, or a thing he has to accept and that is not the one he `accepted`, is refused.
    def turn_on(name, accepted: nil)
      raise Brain::Error::ForbiddenPresence, I18n.t("phones.refusals.in_person") unless Current.voice == "owner"
      Demo.refuse_inside
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.no_port"), field: "port") unless (door = Brain::PhonePort.number)
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.no_way"), field: "extension") unless (given = giver(name))
      look = Phone::Look.of(name)
      raise Brain::Error::Validation.new(look.problem.title, field: "extension") if look.problem
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.accept"), field: "accepted") unless look.accepted?(accepted)

      turn_off
      ask(name, given, door, look.accept&.what)
    end

    # Closes the door, then asks the extension to take the address back: one that fails, or never answers, leaves the door closed.
    # Open to every presence, as an extension's own switch is. Answers whether no address is left on, one an earlier call could not take
    # back among them, so it may be asked again. A phone that was asking to come in asks again by the next address.
    def turn_off
      if (way = kept)
        File.rename(path, leaving_path(way.extension))
        Rails.error.handle { Device.forget_pairing }
        Device.drop_sockets
      end
      take_back
    end

    # An extension that goes off takes its way with it, whoever turned it off (Extension::PhoneWay). The door is closed by the switch
    # itself (`open`); the address goes once the switch is committed, and is no part of what the request offers to undo.
    def left_by(name)
      ActiveRecord.after_all_transactions_commit do
        Current.set(presence: "system", recorded_event_ids: []) { Rails.error.handle { turn_off } } if kept&.extension == name
      end
    end

    # Once Brain's server is up and knows its number (Brain::PhonePort::Plugin): an address whose port is no longer Brain's, or whose
    # extension is off or gone, is taken back, and so is one that a cut, or a failure, left on.
    def settle
      Current.set(presence: "system") { open ? take_back : turn_off }
    end

    # What the open file says, or nil: one that is not there, cannot be read or is not Brain's own words opens nothing.
    def kept
      said = JSON.parse(path.read, symbolize_names: true)
      new(**said.slice(:extension, :address, :door)) if said.is_a?(Hash)
    rescue SystemCallError, JSON::ParserError, EncodingError, ArgumentError, TypeError
      nil
    end

    def path = folder.join(FILE_NAME)

    # The extensions whose address may still be on, with the door closed.
    def leaving = folder.glob("#{LEAVING}*.json").map { it.basename(".json").to_s.delete_prefix(LEAVING) }.sort

    # The class that gives the way of an extension that is on.
    def giver(name)
      Brain::Extensions.registry.entries(:phone_way).find { it.extension == name.to_s }&.attributes&.fetch(:with)&.constantize if Brain::Extensions.on?(name)
    end

    private
      # Remembers the way as one to take back before the extension is asked, and opens the door last, when it is recorded.
      def ask(name, given, door, accepted)
        keep name, nil, door
        address = Brain::Extensions.acting_as(name) { given.turn_on(port: door) }
        way = new(extension: name.to_s, address:, door:) if ADDRESS.match?(address.to_s)
        raise Brain::Error::Validation.new(I18n.t("phones.refusals.address"), field: "address") unless way && way.port <= 65_535

        keep name, way.origin, door
        Extension.find_by!(name:).phone_way_opened(way.origin, accepted:)
        File.rename(leaving_path(name), path)
        way
      rescue StandardError
        take_back
        raise
      end

      # Whole or not at all, and the owner's alone.
      def keep(name, address, door)
        draft = folder.join("phone-way-#{SecureRandom.hex(8)}.new")
        File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write({ extension: name.to_s, address:, door: }.to_json) }
        File.rename(draft, leaving_path(name))
      ensure
        FileUtils.rm_f(draft) if draft
      end

      # Each address that may be on, asked back whatever becomes of its event. What is not taken back stays remembered.
      def take_back = leaving.map { |name| record_closed(name).then { take_back_from(name) } }.all?

      def record_closed(name)
        extension = Extension.find_by(name:) or return
        last = extension.events.where(action: %w[ extension_phone_way_opened extension_phone_way_closed ]).order(:id).last
        extension.phone_way_closed(last.particulars["address"]) if last&.action == "extension_phone_way_opened"
      rescue ActiveRecord::ActiveRecordError => error
        Rails.error.report(error, handled: true, context: { phone_way: name })
      end

      def take_back_from(name)
        entry = Brain::Extensions.registry.entries(:phone_way).find { it.extension == name } or return false

        Brain::Extensions.acting_as(name) { entry.attributes[:with].constantize.turn_off }
        leaving_path(name).delete
        true
      rescue StandardError => error
        Rails.error.report(error, handled: true, context: { phone_way: name })
        false
      end

      def folder = Rails.root.join(ENV.fetch("BRAIN_DATA_DIR", "storage"))

      def leaving_path(name) = folder.join("#{LEAVING}#{name}.json")
  end

  def initialize(extension:, address:, door:)
    parts = ADDRESS.match(address) or raise ArgumentError, "not an address"
    @extension, @host, @port, @door = extension, parts[:host], (parts[:port] || 443).to_i, door
  end

  def standing?
    door == Brain::PhonePort.number && !door.nil? && self.class.giver(extension).present?
  end

  # As a browser writes it in `Host`, which leaves the usual port out.
  def authority = port == 443 ? host : "#{host}:#{port}"

  def origin = "https://#{authority}"

  # The headers, as Rack names them, that say a request may not come in by this way.
  def refuses
    giver = self.class.giver(extension)
    giver.respond_to?(:refuses) ? giver.refuses.map { "HTTP_#{it.to_s.upcase.tr("-", "_")}" } : []
  end
end

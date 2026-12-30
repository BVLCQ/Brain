# The one address the owner's phone reaches this Brain by (N-14, ADR-0035 items 1, 4 and 11), which the extension of a `phone_way`
# gives and takes back. The Core keeps it, and the phone's door answers nothing while there is none.
#
# It is a file of the data folder, the owner's alone, and no row: so no copy he restores, and no import, opens the door. It holds
# only for the port it was turned on with, since an address that sends its traffic elsewhere reaches a program that is not Brain.
#
# The file's name says where the way stands: `phone-way.json` is open, and `phone-way-leaving-<extension>.json` is a door that is
# closed with an address that may still be on at the extension. One rename takes it from one to the other, so a cut anywhere leaves the
# door closed and the address remembered. What was left on is asked for again at the next start (`settle`) and each minute (`watch`).
# `phone-way-resting.json` is the one Brain took back as it stopped (`rest`): his word for it stands, and the next start turns the same
# address on again.
class Phone::Way
  FILE_NAME = "phone-way.json"
  RESTING = "phone-way-resting.json"
  LEAVING = "phone-way-leaving-"
  LOCK = "phone.lock"
  # How long, in seconds, one that turns a way on or takes one back waits for another that does.
  PATIENCE = 30
  # The same as Brain stops: more than a look that has the lock takes (Phone::Look::Asked), and less than the stop has (Brain::PhonePort::REST).
  REST_PATIENCE = 6
  # One `https` name in lower case, with a port when it is not 443, and nothing after it.
  ADDRESS = %r{\Ahttps://(?<host>(?=.{1,253}(?::|/?\z))[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+)(:(?<port>[1-9]\d{1,4}))?/?\z}

  # What an extension's code may fail with while Brain goes on: also a method it left out, and one that calls itself for ever.
  FAILURES = [ StandardError, ScriptError, SystemStackError ].freeze

  # The extension could not turn its address on. What it said of it is its own words, for the log.
  class Failed < StandardError; end

  # It says what stops it, found only as it turned on: `look` is that, to be drawn in place of the page's (Brain::Extensions::PhoneWayRefused).
  class Refused < StandardError
    attr_reader :look

    def initialize(look)
      @look = look
      super("the way was not turned on")
    end
  end

  attr_reader :extension, :host, :port, :door

  class << self
    # The way that is on now, or nil: the file says so, its extension is on, and its traffic comes to the port Puma listens on.
    def open
      kept if kept&.standing?
    end

    # Turns the way of the extension `name` on, and any other off first. His act in person: no agent, relaying him or not, and no
    # phone opens the door. The extension is asked again how it stands (Phone::Look), so what the page showed a while ago opens nothing:
    # a problem, or a thing he has to accept and that is not the one he `accepted`, is refused. One that is on already stays as it is, with
    # the phone that is coming in by it.
    def turn_on(name, accepted: nil)
      raise Brain::Error::ForbiddenPresence, I18n.t("phones.refusals.in_person") unless Current.voice == "owner"
      Demo.refuse_inside
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.no_port"), field: "port") unless (door = Brain::PhonePort.number)
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.no_way"), field: "extension") unless (given = giver(name))
      on = open
      return on if on&.extension == name.to_s

      look = Phone::Look.now(name)
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.problem"), field: "extension") if look.problem
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.accept"), field: "accepted") unless look.accepted?(accepted)

      alone do
        # Another press may have opened it while this one waited.
        on = open
        next on if on&.extension == name.to_s

        close
        take_back
        ask(name, given, door, look.accept&.what)
      end or raise Brain::Error::Validation.new(I18n.t("phones.refusals.busy"), field: "extension")
    end

    # Opens the program of his that the way needs, in his session on this computer. It takes the press itself, which alone says
    # `Current.opening_program`: never a phone, an agent, relaying him or not, or a page being drawn. It runs as the extension and writes nothing.
    # Which program is the extension's own to find: nothing of a request or of a `look` reaches it.
    def open_program(name)
      raise Brain::Error::ForbiddenPresence, I18n.t("phones.refusals.in_person") unless Current.voice == "owner" && Current.opening_program == name.to_s
      Demo.refuse_inside
      opened = begin
        reading(name) { it.respond_to?(:open_program) && [ it.open_program ] }
      rescue *FAILURES => error
        Rails.error.report(error, handled: true, context: { phone_way: name })
        raise Failed
      end
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.no_way"), field: "extension") unless opened
    end

    # Closes the door, then asks the extension to take the address back: one that fails, or never answers, leaves the door closed.
    # Open to every presence, as an extension's own switch is. Answers whether no address is left on, one an earlier call could not take
    # back among them, so it may be asked again. A phone that was asking to come in asks again by the next address.
    def turn_off
      close
      leaving.empty? || alone { close; take_back }
    ensure
      Phone::Look::Asked.forget
    end

    # An extension that goes off takes its way with it, whoever turned it off (Extension::PhoneWay). The door is closed by the switch
    # itself (`open`); the address goes once the switch is committed, and is no part of what the request offers to undo.
    def left_by(name)
      ActiveRecord.after_all_transactions_commit do
        Current.set(presence: "system", recorded_event_ids: []) { Rails.error.handle { turn_off } } if name.in?([ kept, resting ].compact.map(&:extension))
      end
    end

    # Once Brain's server is up and knows its number (Brain::PhonePort::Plugin): an address whose port is no longer Brain's, or whose
    # extension is off or gone, is taken back, and so is one that a cut, or a failure, left on. The one that rests goes on again. One that a
    # crash left open stays so only by his word, as the one that rests: he may have restored a copy since.
    def settle
      Current.set(presence: "system") do
        way = kept
        close if way && !(way.standing? && his_word?(way))
        nothing_waits? || alone { take_back(resume) }
      end
    end

    # As Brain stops, with its port held until the process ends (Brain::PhonePort::Plugin): the address goes, so what takes the port after gets
    # no phone's cookie. The lock stays taken until then too, or the minute's look would put the address back behind it. One that rests is
    # asked for as well: a start, or a minute's look, may have been putting it up.
    def rest
      return unless kept || resting

      @resting_lock = File.open(folder.join(LOCK), File::RDWR | File::CREAT, 0o600)
      raise Failed, "the address may still be on: another had the lock as Brain stopped" unless locked?(@resting_lock, patience: REST_PATIENCE)

      way = kept
      File.rename(path, resting_path) if way
      way ||= resting or return
      Current.set(presence: "system") { Brain::Extensions.acting_as(way.extension) { giver(way.extension)&.turn_off } }
    rescue *FAILURES => error
      # Brain stops all the same.
      Rails.error.report(error, handled: true, context: { phone_way: way&.extension })
    end

    # Each minute (Phone::WatchJob): the way that is on is asked how it stands, and one whose problem says that it `closes` is closed, with
    # that as the reason (ADR-0035 item 14). What could not be taken back is asked for again. While another is at it, the next minute does.
    def watch
      return if kept.nil? && nothing_waits?

      Current.set(presence: "system") do
        alone(patience: 0) do
          on = open
          why = Phone::Look.now(on.extension).problem.then { it.title if it&.closes } if on
          close if why
          take_back(why || (resume if Brain::PhonePort.number))
        end
      end
    end

    # What the open file says, or nil: one that is not there, cannot be read or is not Brain's own words opens nothing.
    def kept = way_in(path)

    # The way that was on when Brain stopped, and that is not on again yet: the extension's program may start after Brain does.
    def resting = way_in(resting_path)

    # What the extension `name` may know of its own way (Brain::Extensions.phone_way).
    def told(name)
      state, said = if (way = kept)&.extension == name then [ :open, { address: way.origin, door: way.door } ]
      elsif (way = resting)&.extension == name then [ :resting, { address: way.origin, door: way.door } ]
      elsif (left = words_of(leaving_path(name))) then [ :leaving, left ]
      end
      Brain::Extensions::PhoneWay.new(port: Brain::PhonePort.number, computer_ports: Brain::PhonePort.computer, state:, address: said&.dig(:address), sent_to: said&.dig(:door))
    end

    # The event of the closing when Brain closed the way by itself, for a reason, and he did not open one since.
    def closed_for_a_reason
      Event.where(action: %w[ extension_phone_way_opened extension_phone_way_closed ]).order(:id).last&.then { it if it.particulars["why"] && giver(it.particulars["extension"]) }
    end

    def path = folder.join(FILE_NAME)

    # The extensions whose address may still be on, with the door closed.
    def leaving = folder.glob("#{LEAVING}*.json").map { it.basename(".json").to_s.delete_prefix(LEAVING) }.sort

    # The class that gives the way of an extension that is on.
    def giver(name)
      Brain::Extensions.registry.entries(:phone_way).find { it.extension == name.to_s }&.attributes&.fetch(:with)&.constantize if Brain::Extensions.on?(name)
    end

    # What the class of that extension answers to a question that changes nothing (how it stands, its title, what it refuses), whoever asked:
    # as the extension, with no voice but its own, and nothing written.
    def reading(name)
      Current.set(presence: "system", via: nil, device: nil, lent_voice: nil, caller_voice: nil, letting_in: nil, opening_program: nil) do
        Brain::Extensions.acting_as(name) { ActiveRecord::Base.while_preventing_writes { giver(name)&.then { yield it } } }
      end
    end

    private
      # Closes the door, with the address remembered as one to take back. Never waits, and answers nothing.
      def close
        closed = [ path, resting_path ].filter_map { |file| way_in(file)&.then { File.rename(file, leaving_path(it.extension)) } }
        return if closed.empty?

        Rails.error.handle { Device.forget_pairing }
        Device.drop_sockets
        nil
      rescue Errno::ENOENT
        # Another closed it in between.
        nil
      end

      # One at a time, among all of Brain's processes: the minute's look runs in another one, and never takes for a leftover the address that is
      # being turned on. Answers what the block does, or false when another has it for all of `patience`.
      def alone(patience: PATIENCE)
        File.open(folder.join(LOCK), File::RDWR | File::CREAT, 0o600) do |lock|
          locked?(lock, patience:) && yield
        ensure
          # Closing the file is not enough: a queue forked meanwhile has it open too, and would keep the lock.
          lock.flock(File::LOCK_UN)
        end
      end

      def locked?(lock, patience:)
        waited = 0
        until lock.flock(File::LOCK_EX | File::LOCK_NB)
          return false if waited >= patience
          sleep 0.1
          waited += 0.1
        end
        true
      end

      def nothing_waits? = resting.nil? && leaving.empty?

      # Turns the address that rests on again: that one or none, since he was asked about no other. A program that is not up yet is asked again
      # in a minute; what would not go away by waiting closes the door. Answers why it closed, when there is a why.
      def resume
        way = resting or return
        return close unless way.standing? && his_word?(way)

        look = Phone::Look.now(way.extension)
        return look.problem.title.tap { close } if look.problem&.closes
        return if look.problem
        return close unless look.accepted? && again(way) == way.origin

        File.rename(resting_path, path)
        nil
      rescue Refused => refused
        problem = refused.look.problem
        problem.title.tap { close } if problem.step == "address"
      rescue Failed
        nil
      rescue StandardError => error
        Rails.error.report(error, handled: true, context: { phone_way: way.extension }).then { nil }
      end

      # Whether the last that History has of the extension's way is his turning on of this very address. The database may be another one by now:
      # a copy he restored while Brain was stopped, which never heard of it or in which he had turned it off.
      def his_word?(way)
        last = last_word_on(Extension.find_by(name: way.extension))
        last&.action == "extension_phone_way_opened" && last.particulars["address"] == way.origin
      end

      def last_word_on(extension)
        extension&.events&.where(action: %w[ extension_phone_way_opened extension_phone_way_closed ])&.order(:id)&.last
      end

      # What the extension answers for the address that rested, as Brain writes one; nil when it is none.
      def again(way)
        address = turned_on(way.extension, giver(way.extension), way.door)
        new(extension: way.extension, address:, door: way.door).origin if ADDRESS.match?(address.to_s)
      end

      def way_in(file)
        said = words_of(file)
        new(**said.slice(:extension, :address, :door)) if said
      rescue ArgumentError, TypeError
        nil
      end

      def words_of(file)
        said = JSON.parse(file.read, symbolize_names: true)
        said if said.is_a?(Hash)
      rescue SystemCallError, JSON::ParserError, EncodingError
        nil
      end

      # Remembers the way as one to take back before the extension is asked, and opens the door last, when it is recorded.
      def ask(name, given, door, accepted)
        keep name, nil, door
        address = turned_on(name, given, door)
        way = new(extension: name.to_s, address:, door:) if ADDRESS.match?(address.to_s)
        raise Brain::Error::Validation.new(I18n.t("phones.refusals.address"), field: "address") unless way && way.port <= 65_535

        keep name, way.origin, door
        Extension.find_by!(name:).phone_way_opened(way.origin, accepted:)
        File.rename(leaving_path(name), path)
        way
      rescue StandardError
        take_back
        raise
      ensure
        Phone::Look::Asked.forget
      end

      def turned_on(name, given, door)
        Brain::Extensions.acting_as(name) { given.turn_on(port: door) }
      rescue Brain::Extensions::PhoneWayRefused => refusal
        raise Refused.new(Phone::Look.refused(name, refusal)), cause: nil
      rescue *FAILURES => error
        Rails.error.report(error, handled: true, context: { phone_way: name })
        raise Failed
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
      def take_back(why = nil) = leaving.map { |name| record_closed(name, why).then { take_back_from(name) } }.all?

      def record_closed(name, why)
        extension = Extension.find_by(name:) or return
        last = last_word_on(extension)
        extension.phone_way_closed(last.particulars["address"], why:) if last&.action == "extension_phone_way_opened"
      rescue ActiveRecord::ActiveRecordError => error
        Rails.error.report(error, handled: true, context: { phone_way: name })
      end

      def take_back_from(name)
        entry = Brain::Extensions.registry.entries(:phone_way).find { it.extension == name } or return false

        Brain::Extensions.acting_as(name) { entry.attributes[:with].constantize.turn_off }
        leaving_path(name).delete
        true
      rescue *FAILURES => error
        Rails.error.report(error, handled: true, context: { phone_way: name })
        false
      end

      def folder = Rails.root.join(ENV.fetch("BRAIN_DATA_DIR", "storage"))

      def resting_path = folder.join(RESTING)

      def leaving_path(name) = folder.join("#{LEAVING}#{name}.json")
  end

  def initialize(extension:, address:, door:)
    parts = ADDRESS.match(address) or raise ArgumentError, "not an address"
    @extension, @host, @port, @door = extension, parts[:host], (parts[:port] || 443).to_i, door
  end

  def standing?
    # Nothing is asked of the class, which would run in the voice of whoever is here (`present?` asks it two things).
    door == Brain::PhonePort.number && !door.nil? && !!self.class.giver(extension)
  end

  # As a browser writes it in `Host`, which leaves the usual port out.
  def authority = port == 443 ? host : "#{host}:#{port}"

  def origin = "https://#{authority}"

  # The headers, as Rack names them, that say a request may not come in by this way; nil when its extension went off meanwhile.
  def refuses
    self.class.reading(extension) { it.respond_to?(:refuses) ? it.refuses.map { |name| "HTTP_#{name.to_s.upcase.tr("-", "_")}" } : [] }
  end
end

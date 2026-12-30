require "support/test_extension"

# The phone's door with a way on (ADR-0035): the test-only extensions' ways, which turn an address on by noting it down, a
# listener's socket that says the phone's port, and what a browser at that address sends.
module PhoneDoor
  extend ActiveSupport::Concern
  include TestExtension

  PORT = 8840
  HOST = "padaria-demo.rede.example"
  ORIGIN = "https://#{HOST}"
  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 19_0 like Mac OS X)"

  # What an extension gives: `calls` is what it was asked, and `failing` makes its next calls fail. `says` is how it stands (Phone::Look):
  # what it answers, a call, or nil for an extension with no `look`.
  class Way
    class << self
      attr_accessor :address, :calls, :failing, :kept, :window
      attr_reader :says, :title, :phone_program

      # What a page was told a moment ago is not kept for a test's next page.
      def says=(said)
        Phone::Look::Asked.clear
        @says = said
      end

      def title=(title)
        Phone::Look::Asked.clear
        @title = title
      end

      def phone_program=(name)
        Phone::Look::Asked.clear
        @phone_program = name
      end

      def turn_on(port:)
        calls << [ :on, port ]
        raise "o caminho não respondeu" if failing

        address
      end

      # Whether the door was closed already when it was asked.
      def turn_off
        calls << [ :off, Phone::Way.kept.nil? ]
        raise "o caminho não respondeu" if failing
      end

      def refuses = %w[ X-Praca-Publica ]

      def look(port:) = says.respond_to?(:call) ? says.call(port) : says

      def open_program = calls << [ :program ]

      def respond_to?(name, *) = name == :look ? !says.nil? : name == :title ? !title.nil? : name == :open_program ? !!window : name == :phone_program ? !phone_program.nil? : super
    end
  end

  Listener = Struct.new(:ip_port) do
    def to_io = self
    def local_address = self
  end

  included do
    setup do
      @data_dir, @data_before = Dir.mktmpdir, ENV["BRAIN_DATA_DIR"]
      ENV["BRAIN_DATA_DIR"] = @data_dir
      Brain::PhonePort.number = PORT
      PhonesController::PACE.clear
      [ Batches, Caderno ].each do |extension|
        extension.const_set(:PhoneWay, Class.new(Way)) unless extension.const_defined?(:PhoneWay, false)
        extension::PhoneWay.address, extension::PhoneWay.calls, extension::PhoneWay.failing, extension::PhoneWay.says, extension::PhoneWay.title, extension::PhoneWay.window, extension::PhoneWay.phone_program = ORIGIN, [], false, nil, nil, nil, nil
      end
      turn_on_test_extension
    end

    teardown do
      # What waits for a phone is in the process's memory, and the next test's phone has the same id.
      Device.find_each { Phone::Said.take(it) }
      Phone::Pressed.forget
      Brain::PhonePort.number = nil
      @data_before ? ENV["BRAIN_DATA_DIR"] = @data_before : ENV.delete("BRAIN_DATA_DIR")
      FileUtils.rm_rf(@data_dir)
    end
  end

  def open_way
    in_person { Phone::Way.turn_on("batches") }
  end

  def in_person(&) = Current.set(presence: "owner", via: "ui", &)

  # A request the phone's listener accepted, as the way's proxy hands it over: in plain text, from this machine.
  def door(verb, path, cookie: nil, host: HOST, origin: (ORIGIN unless verb.in?(%w[ GET HEAD ])), port: PORT, params: nil, **headers)
    env = { "HTTP_HOST" => host, "HTTP_ORIGIN" => origin, "HTTP_COOKIE" => (cookie && "#{Phone::Door::COOKIE}=#{cookie}"), "HTTP_ACCEPT" => "text/html",
      "HTTP_USER_AGENT" => IPHONE, "REMOTE_ADDR" => "127.0.0.1", "puma.socket" => Listener.new(port), params: }.merge(headers.transform_keys(&:to_s)).compact
    Rack::MockRequest.new(Rails.application).request(verb, path, env)
  end

  def assert_nothing(answer, message = nil)
    assert_equal [ 404, "" ], [ answer.status, answer.body ], message
    assert_empty answer.headers.keys.map(&:downcase) - %w[ content-type cache-control content-length ], message
  end

  # The secret of a phone that offered the code, and its row.
  def pair(code = in_person { Device.start_pairing }.pairing_code)
    answer = door("POST", "/celular", params: { code: })
    [ secret_in(answer), Device.waiting ]
  end

  # "Abrir o …", pressed for this extension.
  def press_open(name) = in_person { Current.set(opening_program: name) { Phone::Way.open_program(name) } }

  # "É este", pressed for this phone.
  def let_in(device, **said)
    in_person { Current.set(letting_in: device.id) { device.let_in(number: device.number, **said) } }
  end

  def authorized
    secret, device = pair
    let_in(device)
    [ secret, device ]
  end

  def secret_in(answer) = answer["set-cookie"].to_s[/\A#{Phone::Door::COOKIE}=([\w-]+)/, 1]
end

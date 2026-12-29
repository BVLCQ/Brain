require "test_helper"
require "support/phone_door"

# Pairing takes both screens (ADR-0035 item 7), and what ends a phone's access (items 6 and 11).
class Device::PairingTest < ActiveSupport::TestCase
  include PhoneDoor

  STRANGERS = [ { presence: "agent" }, { presence: "agent", quote: "autoriza o meu celular" }, { presence: "unattended" }, { presence: "system" }, { presence: "owner", via: "phone" },
    { presence: "owner", actor_kind: "extension", actor_name: "batches" }, {} ].freeze

  setup { open_way }

  test "a code is eight characters a person reads one way, and Brain keeps only what it cannot be read from" do
    device = in_person { Device.start_pairing }

    assert_match(/\A[0-9A-HJKMNP-TV-Z]{8}\z/, device.pairing_code)
    assert_equal device.pairing_code, Device.find(device.id).pairing_code, "the page shows it again while it waits"
    assert_not_includes device.attributes.values.map(&:to_s), device.pairing_code
    assert_not_equal Digest::SHA256.hexdigest(device.pairing_code), device.code_digest
    assert_equal 2.minutes, Device::Pairing::GOOD_FOR
    assert_in_delta 2.minutes, device.code_ends_at - Time.current, 5
  end

  test "the right code gives the phone a number and nothing else, however he types it" do
    [ ->(code) { code }, ->(code) { " #{code.downcase.insert(4, "-")} " }, ->(code) { code.tr("01", "OI") }, ->(code) { code.tr("1", "l") } ].each do |typed|
      code = in_person { Device.start_pairing }.pairing_code
      secret = Device.offer(typed.call(code), user_agent: IPHONE)
      device = Device.waiting

      assert_match Phone::Door::SECRET, secret
      assert_equal [ true, false, "iphone", "iPhone" ], [ device.offered?, device.let_in?, device.kind, device.name ]
      assert_match(/\A\d\d\z/, device.number)
      assert_equal device, Device.by_secret(secret)
    end
    assert_empty Event.where(action: "device_authorized")
  end

  test "five wrong tries end the code, and the right one after them is worth nothing" do
    code = in_person { Device.start_pairing }.pairing_code

    4.times { assert_nil Device.offer("ZZZZZZZZ") }
    assert_equal 4, Device.waiting.code_tries
    assert_nil Device.why_ended
    assert_nil Device.offer("")
    assert_equal [ nil, "tries" ], [ Device.waiting, Device.why_ended ]
    assert_nil Device.offer(code)
  end

  test "a code is for one phone, for two minutes, and until another takes its place" do
    first = in_person { Device.start_pairing }.pairing_code
    second = in_person { Device.start_pairing }.pairing_code
    assert_nil Device.offer(first)
    assert Device.offer(second)
    number = Device.waiting.number
    assert_nil Device.offer(second), "the second phone gets nothing"
    assert_equal [ number, 1 ], [ Device.waiting.number, Device.waiting.code_tries ], "and changes nothing of the first's"

    late = in_person { Device.start_pairing }.pairing_code
    travel 2.minutes + 1.second
    assert_nil Device.offer(late)
    assert_equal "late", Device.why_ended
  end

  test "dies with the Brain that made it" do
    code = in_person { Device.start_pairing }.pairing_code
    key = Device::Pairing::KEY
    silence_warnings { Device::Pairing.const_set(:KEY, SecureRandom.random_bytes(32)) }

    assert_nil Device.offer(code)
  ensure
    silence_warnings { Device::Pairing.const_set(:KEY, key) }
  end

  test "one that waited when Brain stopped, or that came in a copy, is gone when the server starts" do
    pair
    boots = Brain::NativeExtensions.method(:boot?)
    [ false, true ].each do |server|
      Brain::NativeExtensions.define_singleton_method(:boot?) { server }
      load Rails.root.join("config/initializers/phone.rb")
      assert_equal (server ? 0 : 1), Device.where(status: "pareando").count
    end
  ensure
    Brain::NativeExtensions.define_singleton_method(:boot?, boots)
  end

  test "lets in the phone whose number he was shown, and records it with his word" do
    secret, device = pair
    in_person { device.let_in(number: device.number) }

    assert_equal [ "autorizado", nil, nil ], device.reload.then { [ it.status, it.code_digest, it.code_ends_at ] }
    assert Device.by_secret(secret).let_in?
    assert_in_delta 30.days, device.session_ends_at - Time.current, 5
    event = device.events.sole
    assert_equal [ "device_authorized", "owner", { "name" => "iPhone", "kind" => "iphone" } ], [ event.action, event.presence, event.particulars ]
  end

  test "lets in nothing by another number, too late, or before a phone offered the code" do
    waiting = in_person { Device.start_pairing }
    assert_raises(Brain::Error::Validation) { in_person { waiting.let_in(number: waiting.number) } }

    _, device = pair
    wrong = format("%02d", (device.number.to_i + 1) % 100)
    [ wrong, "", nil ].each { |number| assert_raises(Brain::Error::Validation) { in_person { device.let_in(number:) } } }
    travel 2.minutes + 1.second
    assert_raises(Brain::Error::Validation) { in_person { device.let_in(number: device.number) } }
    assert_equal "pareando", device.reload.status
  end

  test "nobody but him, at the computer, starts a pairing or lets a phone in" do
    _, device = pair
    STRANGERS.each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.inspect) { Current.set(who) { device.let_in(number: device.number) } }
      assert_raises(Brain::Error::ForbiddenPresence, who.inspect) { Current.set(who) { Device.start_pairing } }
    end
    assert_equal [ device ], Device.where(status: "pareando").to_a
  end

  test "taking a phone away is his, by his hand or an agent's with his words, and has no way back" do
    _, device = authorized
    (STRANGERS - [ STRANGERS.second ]).each { |who| assert_raises(Brain::Error, who.inspect) { Current.set(who) { device.take_away } } }
    assert Device.find(device.id).let_in?

    Current.set(presence: "agent", quote: "perdi o celular", via: "cli") { device.reload.take_away }
    assert_equal [ "retirado", nil, "iPhone" ], device.reload.then { [ it.status, it.session_digest, it.name ] }
    event = Event.last
    assert_equal [ "device_taken_away", "perdi o celular" ], [ event.action, event.quote ]
    assert_raises(Event::Undoable::Refused) { in_person { event.undo } }
    assert_raises(Brain::Error::Validation) { in_person { device.take_away } }
  end

  test "undoing the authorisation takes the phone away" do
    secret, device = authorized
    in_person { device.events.sole.undo }

    assert_nil Device.by_secret(secret)
    assert_equal "device_taken_away", Event.last.action
  end

  test "Tirar todos takes each phone that is in, and each a restore had shut" do
    devices = Array.new(2) { authorized.last }
    devices.second.update_columns(status: "retirado", taken_away_at: Time.current)
    in_person { Device.take_all_away }

    assert_equal [ [ "retirado", nil ] ] * 2, devices.map { it.reload.values_at(:status, :session_digest) }
    assert_equal 2, Event.where(action: "device_taken_away").count
  end

  test "the status and the end are judged together, and a use never brings back a phone taken away meanwhile" do
    _, device = authorized
    device.update_columns(session_ends_at: 1.second.ago)
    assert_not device.let_in?

    stale = Device.find(device.id).tap { it.last_used_at = 1.hour.ago }
    in_person { device.take_away }
    assert_equal false, stale.note_use
    assert_not Device.find(device.id).let_in?
  end
end

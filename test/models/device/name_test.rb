require "test_helper"
require "support/phone_door"

# A phone's name (Configurações › Celular): what History says did it, so his alone to give.
class Device::NameTest < ActiveSupport::TestCase
  include DiskFixtures, PhoneDoor

  setup { open_way }

  test "comes in by the name he gives it, or keeps the one it came with" do
    { "Celular da bancada" => "Celular da bancada", "" => "iPhone", "  \u2003 " => "iPhone 2", "\u200B\u202E" => "iPhone 3", nil => "iPhone 4" }.each do |typed, name|
      _, device = pair
      in_person { device.let_in(number: device.number, name: typed) }
      assert_equal name, device.reload.name, typed.inspect
    end
    assert_equal "Celular da bancada", Event.where(action: "device_authorized").first.particulars["name"]
  end

  test "one too long is refused, and the phone still waits" do
    _, device = pair
    refused = assert_raises(Brain::Error::Validation) { in_person { device.let_in(number: device.number, name: "x" * 200) } }
    assert_equal I18n.t("phones.refusals.name", max: 80), refused.message
    assert device.reload.offered?
  end

  test "is changed by him alone, with an undo, and nothing is recorded when it is the same" do
    _, device = authorized
    [ { presence: "agent" }, { presence: "agent", quote: "muda o nome" }, { presence: "unattended" }, { presence: "owner", via: "phone" } ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.inspect) { Current.set(who) { device.rename("Outro") } }
    end
    [ "", "\u200B", "x" * 81 ].each { |name| assert_raises(Brain::Error::Validation, name.inspect) { in_person { Device.find(device.id).rename(name) } } }
    device.reload

    in_person { device.rename("  Celular   da bancada ") }
    assert_equal "Celular da bancada", device.reload.name
    assert_no_difference(-> { Event.count }) { in_person { device.rename("Celular da bancada") } }

    in_person { Event.find_by!(action: "device_renamed").undo }
    assert_equal "iPhone", device.reload.name
  end

  test "the number is of one pairing: a new code ends the one before, by its id" do
    _, first = pair
    in_person { Device.start_pairing }
    in_person { Device.forget_pairing(first.id) }
    assert Device.waiting, "the newer one still waits"
    in_person { Device.forget_pairing(Device.waiting.id) }
    assert_nil Device.waiting
  end

  test "a way that goes off ends the pairing that waits" do
    pair
    in_person { Phone::Way.turn_off }
    assert_empty Device.all
  end
end

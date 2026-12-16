require "test_helper"

# A door's consent when its extension turns on and off (spec/11 §5.6, O-07, ADR-0003), with the test-only `batches`
# extension and its declared door, the Quadro de fornadas: asked the first time, kept while the extension is off, and
# back with it, while every run through the door is still approved on its exact payload.
class Extension::DoorConsentTest < ActiveSupport::TestCase
  include TestExtension

  test "takes the door's consent the first time, with the extension, in one transaction" do
    turned_on = acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board", "batch_board" ]) }

    assert_equal %w[ batches ], turned_on
    door = DoorSetting.find_by!(door: "batch_board")
    assert door.enabled
    assert door.open?
    event = door.events.sole
    assert_equal [ "door_setting_enabled", "owner", { "door" => "batch_board" } ], [ event.action, event.presence, event.particulars ]
  end

  test "turns on with the door closed when the owner leaves it unconsented" do
    acting_as(:owner) { Extension.turn_on("batches") }

    assert Brain::Extensions.on?("batches")
    assert_not DoorSetting.of([ "batch_board" ]).sole.open?
    assert_not DoorSetting.exists?(door: "batch_board")
  end

  test "closes the door while its extension is off, keeps the consent, and brings it back without asking (O-07)" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    acting_as(:owner) { @test_extension.reload.turn_off }

    door = DoorSetting.find_by!(door: "batch_board")
    assert door.enabled, "the consent is kept"
    assert_not door.open?, "a door is closed while its extension is off"

    assert_no_difference -> { door.events.count } do
      acting_as(:owner) { Extension.turn_on("batches") }
    end
    assert door.reload.open?
  end

  test "still asks every run of the door on its exact payload after it comes back" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    door = DoorSetting.find_by!(door: "batch_board")
    acting_as(:owner) { Approval.grant(door, via: "ui", payload: "Broa de milho, forno 2") }

    acting_as(:owner) { @test_extension.reload.turn_off }
    acting_as(:owner) { Extension.turn_on("batches") }

    assert Approval.verify(door, payload: "Broa de milho, forno 2")
    assert_raises(Brain::Error::GateRequired) { Approval.verify(door, payload: "Pão de queijo, forno 1") }
  end

  test "takes the consent from the owner relayed with his words, and from nobody else, turning nothing on then" do
    acting_as(:relay) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    assert DoorSetting.find_by!(door: "batch_board").enabled

    DoorSetting.find_by!(door: "batch_board").destroy!
    acting_as(:owner) { @test_extension.reload.turn_off }

    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_raises(refusal, who.to_s) { acting_as(who) { Extension.turn_on("batches", consent: [ "batch_board" ], **provenance_of(who)) } }
      assert_not Brain::Extensions.on?("batches"), who
      assert_not DoorSetting.exists?(door: "batch_board"), who
    end
  end

  test "lets an agent turn the extension on, whose earlier consent then comes back, and approves nothing" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    acting_as(:owner) { @test_extension.reload.turn_off }

    assert_no_difference -> { Approval.count } do
      acting_as(:agent) { Extension.turn_on("batches", **provenance_of(:agent)) }
    end
    assert DoorSetting.find_by!(door: "batch_board").open?
  end

  test "refuses consent to a door that is not of the chain, and turns nothing on" do
    error = assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension.turn_on("batches", consent: [ "focus" ]) } }

    assert_equal :door_foreign, error.reason
    assert_no_match(/translation missing/i, error.message)
    assert_not Brain::Extensions.on?("batches")
    assert_not DoorSetting.exists?(door: "focus")
  end

  test "lists the extension's door on Portas only while the extension is on, after the Core's" do
    assert_equal DoorSetting::LISTED, DoorSetting.listed.map(&:door)

    acting_as(:owner) { Extension.turn_on("batches") }

    assert_equal DoorSetting::LISTED + %w[ batch_board ], DoorSetting.listed.map(&:door)
    door = DoorSetting.listed.last
    assert_equal [ "batches", "Quadro de fornadas", "Publica as fornadas do dia no quadro da loja." ], [ door.extension, door.title, door.purpose ]
  end

  test "accepts the doors the loaded extensions declare, and no other" do
    assert DoorSetting.new(door: "batch_board").valid?
    assert_not DoorSetting.new(door: "padaria_board").valid?
    assert_nil DoorSetting.new(door: "backup").extension
  end

  test "turns off, and undoes, a door saved by an extension that is no longer loaded" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    door = DoorSetting.find_by!(door: "batch_board")
    Brain::Extensions.registry = @official_registry

    acting_as(:owner) { door.reload.turn_off }
    assert_not door.reload.enabled
    acting_as(:owner) { Event.where(action: "door_setting_disabled").sole.undo }
    assert door.reload.enabled
    assert_not door.open?, "an unloaded extension's door stays closed"
    assert_not DoorSetting.new(door: "padaria_board").valid?, "a new door is still checked against the loaded ones"
  end
end

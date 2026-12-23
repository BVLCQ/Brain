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

  test "lets an agent turn on again what an agent turned off, whose earlier consent then comes back, and approves nothing" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    acting_as(:agent) { @test_extension.reload.turn_off(**provenance_of(:agent)) }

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

  test "carries the declaration's fingerprint at consent, whole through unicode, and voids it when the declaration changes" do
    old = swap_declaration("batch_board", tools: [ "fornada\u2028quebra-linha", "fornada\u2029próxima", "fornada\u0085próxima" ])
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    door = DoorSetting.find_by!(door: "batch_board")

    assert door.declaration_fingerprint.present?
    assert_equal Approval.digest(door.declaration), door.declaration_fingerprint, "the consent carries the declaration as it stands"
    assert door.consented?
    assert door.open?
    assert_not door.consent_changed?
    assert_no_difference -> { door.events.count } do
      acting_as(:owner) { door.reload.turn_on }
    end

    # The declaration changes (a tool is taken out): the consent is void, and the same act consents again.
    restore_declaration(old)
    assert_not door.reload.consented?
    assert door.consent_changed?
    assert_not door.open?
    acting_as(:owner) { door.turn_on }
    assert door.reload.consented?
    assert door.open?
  ensure
    restore_declaration(old) if old
  end

  test "the Core's backup declares the folder it goes to, as it runs with nobody asked, and its consent is to that" do
    door = DoorSetting.new(door: "backup")
    assert_equal({ terms: Backup::TERMS, folder: Backup::Folder.current.to_s, uploads: nil }, door.declaration)
    assert_not door.consented?

    acting_as(:owner) { door.turn_on }
    assert door.open?
    door.update!(declaration_fingerprint: "0" * 64)
    assert door.consent_changed?
    assert_not door.open?
  end

  test "another door of the Core declares nothing, and its consent is the switch alone" do
    door = DoorSetting.new(door: "exports")

    assert_nil door.declaration
    assert_nil door.fingerprint
    assert door.consented?
    assert_not door.consent_void?
    assert_not door.open?, "still closed while it is off"

    acting_as(:owner) { door.turn_on }
    assert door.open?
    assert_nil door.declaration_fingerprint
  end

  test "fingerprints the declaration canonically: the same across a fresh read and a reorder of the tools or of the approval modes' keys, another for via, tools or approval" do
    old = swap_declaration("batch_board", tools: [ "fornada_b", "fornada_a" ], approval: { "zeta" => "per_item_exact_payload", "alfa" => "per_item_exact_payload" })
    door = DoorSetting.new(door: "batch_board")
    stamped = door.fingerprint

    assert_equal stamped, DoorSetting.of([ "batch_board" ]).sole.fingerprint, "a fresh read of one registration digests the same"
    assert_equal stamped, Approval.digest({ extension: "batches", via: "local", tools: [ "fornada_a", "fornada_b" ], approval: { "alfa" => "per_item_exact_payload", "zeta" => "per_item_exact_payload" } }),
      "the declaration as it is hashed: the tools sorted, the keys in Approval.digest's canonical order"

    swapped = swap_declaration("batch_board", tools: [ "fornada_a", "fornada_b" ], approval: { "alfa" => "per_item_exact_payload", "zeta" => "per_item_exact_payload" })
    assert_equal stamped, door.fingerprint, "a reorder of the tools or of the approval modes' keys is no change"
    restore_declaration(swapped)

    [ { via: "agent" }, { tools: [ "fornada_a", "fornada_b", "fornada_c" ] }, { tools: [ "fornada_a" ] },
      { approval: { "alfa" => "per_item_exact_payload" } }, { approval: { "alfa" => "standing", "zeta" => "per_item_exact_payload" } } ].each do |change|
      swapped = swap_declaration("batch_board", **change)
      assert_not_equal stamped, door.fingerprint, "moved by #{change.inspect}"
      restore_declaration(swapped)
    end
  ensure
    restore_declaration(old) if old
  end

  test "ties the consent to the extension that declares the door: another one with the same door, tools and approval inherits nothing" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    door = DoorSetting.find_by!(door: "batch_board")
    assert door.open?

    old = swap_declaration("batch_board", extension: "google")
    assert_equal old.attributes, Brain::Extensions.registry.entries(:door).find { it.key == "batch_board" }.attributes, "the same declaration but for whose it is"
    assert door.consent_changed?
    assert_not door.open?
  ensure
    restore_declaration(old) if old
  end

  test "undoes the switch both ways with the fingerprint, and an undo never restores a consent the declaration left behind" do
    old = swap_declaration("batch_board", tools: [ "fornada_a", "fornada_b" ])
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    door = DoorSetting.find_by!(door: "batch_board")
    stamped = door.declaration_fingerprint

    # settings.door_on's undo turns the door off: the consent stays stamped, and the door is closed.
    acting_as(:owner) { door.events.sole.undo }
    assert_not door.reload.enabled
    assert_equal stamped, door.declaration_fingerprint, "the consent is kept while the door is off"
    assert door.consented?
    assert_not door.open?

    # settings.door_off's undo turns it on again, with the consent as it was, the act recorded again.
    acting_as(:owner) { door.events.order(:id).last.undo }
    assert door.reload.enabled
    assert door.open?
    assert_equal stamped, door.declaration_fingerprint, "nothing changed in between: the same consent"
    assert_equal %w[ door_setting_enabled door_setting_disabled door_setting_enabled ], door.events.order(:id).pluck(:action)

    # The declaration changes while the door is off. The undo passes no gate and shows nothing of the change, so it is
    # no consent to it: the switch comes back with the old stamp, void, and the door stays closed until he says yes.
    acting_as(:owner) { door.turn_off }
    restore_declaration(old)
    assert_not door.reload.consented?, "the stamp is stale"
    acting_as(:owner) { door.events.order(:id).last.undo }
    assert door.reload.enabled
    assert_equal stamped, door.declaration_fingerprint, "the undo consented to nothing new"
    assert door.consent_changed?
    assert_not door.open?

    # Nor does a relay's undo, whatever his words, though he may undo: the gate's literal yes is what consents.
    acting_as(:owner) { door.turn_off }
    acting_as(:relay) { door.events.order(:id).last.undo(**provenance_of(:relay)) }
    assert door.reload.enabled
    assert_not door.open?

    acting_as(:owner) { door.turn_on }
    assert door.open?, "his own yes consents to the declaration now"
  ensure
    restore_declaration(old) if old
  end

  test "a door whose declaration changed while its extension was off comes back void, is asked again with the extension, and the owner's yes consents to the declaration now" do
    old = swap_declaration("batch_board", tools: [ "fornada_a", "fornada_b" ])
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    door = DoorSetting.find_by!(door: "batch_board")
    acting_as(:owner) { @test_extension.reload.turn_off }
    restore_declaration(old)
    assert_not door.reload.consented?, "the stamp is stale"
    assert_not door.consent_void?, "while the extension is off the door is closed, not void"
    assert_not door.open?

    # Back on without a word: the door is on, its consent void — the run refuses, asking for consent again.
    acting_as(:owner) { Extension.turn_on("batches") }
    assert door.reload.enabled
    assert door.consent_changed?
    assert_not door.open?

    # The activation asks about it again, as about a door never consented, and does not list it as restored.
    acting_as(:owner) { @test_extension.reload.turn_off }
    activation = Extension::Activation.new("batches")
    assert_equal [ door ], activation.asked_doors
    assert_empty activation.restored_doors
    assert_not activation.immediate?, "the dialog stands: a consent is asked"

    # The owner's yes, through the extension's dialog (consent_to_doors), consents to the declaration now.
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    assert door.reload.open?
    assert_not door.consent_changed?
    assert_equal door.fingerprint, door.declaration_fingerprint
    assert_equal %w[ door_setting_enabled door_setting_enabled ], door.events.order(:id).pluck(:action)
  ensure
    restore_declaration(old) if old
  end

  test "an agent alone, or nobody, cannot undo a door's turning off into a consent: the act is the owner's" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    door = DoorSetting.find_by!(door: "batch_board")
    acting_as(:owner) { door.turn_off }
    stamped = door.declaration_fingerprint

    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_raises(refusal, who.to_s) { acting_as(who) { door.events.order(:id).last.undo(**provenance_of(who)) } }
      assert_not door.reload.enabled, who.to_s
      assert_equal stamped, door.reload.declaration_fingerprint
    end
    assert_equal %w[ door_setting_enabled door_setting_disabled ], door.events.order(:id).pluck(:action), "nothing recorded"

    # Nor by switching the extension off and on, which any present voice may: the door he turned off stays off.
    acting_as(:agent) { @test_extension.reload.turn_off(**provenance_of(:agent)) }
    acting_as(:agent) { @test_extension.reload.turn_on(**provenance_of(:agent)) }
    assert_not door.reload.enabled

    # Nor by the redo of a consent he took back with Desfazer (issue #70's ruling: his no holds).
    acting_as(:owner) { door.turn_on }
    acting_as(:owner) { door.events.order(:id).last.undo }
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_raises(refusal, who.to_s) { acting_as(who) { door.events.order(:id).last.undo(**provenance_of(who)) } }
      assert_not door.reload.enabled, who.to_s
    end
  end

  private
    # The declaration the tests change: the registry holds the loader's registrations, frozen — the test swaps the
    # door's entry the way the loader would after a manifest change, and puts the old one back.
    def swap_declaration(door, extension: nil, tools: nil, via: nil, approval: nil)
      registry = Brain::Extensions.registry
      old = registry.entries(:door).find { it.key == door }
      registry.entries(:door).reject! { it.equal?(old) }
      registry.register(:door, extension: extension || old.extension, key: door, via: via || old.attributes[:via],
        tools: tools || old.attributes[:tools], approval: approval || old.attributes[:approval])
      old
    end

    def restore_declaration(old)
      return unless old

      registry = Brain::Extensions.registry
      registry.entries(:door).reject! { it.key == old.key }
      registry.entries(:door) << old
    end
end

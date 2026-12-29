require "test_helper"

# The phones he let in (P8-13, ADR-0035 items 6, 7 and 10). What a row may be is held by the database itself, whoever writes it.
class DeviceTest < ActiveSupport::TestCase
  SESSION, OTHER, CODE = %w[ a b c ].map { it * 64 }

  test "takes a pairing, a phone that is in, and one taken away" do
    assert_equal [ "pareando", 0, nil ], pairing.reload.values_at(:status, :code_tries, :name)
    assert_predicate phone, :persisted?
    assert_predicate phone(session_digest: OTHER, status: "retirado", taken_away_at: Time.current), :persisted?
    assert_predicate phone(session_digest: nil, session_ends_at: nil, status: "retirado", taken_away_at: Time.current), :persisted?
  end

  test "the database refuses two phones with one session, and a second pairing at a time" do
    phone
    assert_refused(/UNIQUE constraint failed: devices.session_digest/) { phone(name: "Android do forno") }
    pairing
    assert_refused(/UNIQUE constraint failed: devices.status/) { pairing(code_digest: OTHER) }
    2.times { phone(session_digest: nil, session_ends_at: nil, status: "retirado", taken_away_at: Time.current) }
  end

  test "the database refuses a row that says two things of itself" do
    { "devices_status" => { status: "perdido" }, "devices_named" => { name: nil }, "devices_session_ends" => { session_ends_at: nil },
      "devices_taken_away" => { status: "retirado" }, "devices_code_while_pairing" => { code_digest: CODE, code_ends_at: Time.current } }.each do |rule, columns|
      assert_refused(/CHECK constraint failed: #{rule}/) { phone(**columns) }
    end
    { "devices_named" => { kind: nil }, "devices_session_ends" => { session_digest: nil }, "devices_taken_away" => { taken_away_at: Time.current } }.each do |rule, columns|
      assert_refused(/CHECK constraint failed: #{rule}/) { phone(**columns) }
    end
    [ { code_digest: nil, code_ends_at: nil }, { code_ends_at: nil } ].each { |columns| assert_refused(/devices_code_while_pairing/) { pairing(**columns) } }
    assert_refused(/NOT NULL constraint failed: devices.code_tries/) { pairing(code_tries: nil) }
  end

  test "judges the name, the kind and the digests before the database does" do
    { name: [ nil, " \u2003", "a" * 81 ], kind: [ nil, "tablet" ], session_digest: [ "", "A" * 64, "#{"a" * 64}\n", "o próprio código" ], code_digest: [ "a" * 63 ], status: [ nil, "perdido" ] }.each do |column, values|
      values.each { |value| assert_not Device.new(**row, column => value).tap(&:validate).errors[column].empty?, "#{column} #{value.inspect}" }
    end
    assert_equal "Celular da bancada", Device.new(name: "  Celular \n da\u2028bancada ").name
    assert Device.new(**row, name: "ç" * 80).valid?
    assert Device.new.tap(&:validate).errors.empty?, "a pairing has neither a name nor a kind"
  end

  test "keeps neither the code nor the session, says neither digest, and the log's filter knows their names" do
    kept = phone(code_digest: nil)
    assert_equal %w[ code_digest code_ends_at code_tries created_at id kind last_used_at name session_digest session_ends_at status taken_away_at updated_at ], Device.column_names.sort
    [ kept.to_json, kept.inspect, kept.serializable_hash.to_s ].each { assert_not_includes it, SESSION }
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    assert_equal %w[ [FILTERED] ], filter.filter("code_digest" => CODE, "session_digest" => SESSION, "code" => "ABCD2345").values.uniq
  end

  test "an event names the phone as it is born, and never after; the phone it names stays" do
    kept = phone
    event = Event.create!(action: "task_closed", device: kept, **SAID)
    alone = Event.create!(action: "task_closed", **SAID)

    assert_equal [ kept, nil ], [ event, alone ].map { it.reload.device }
    assert_equal [ event ], kept.events_from_it.to_a
    assert_raises(ActiveRecord::ReadOnlyRecord) { alone.update!(device: kept) }
    assert_refused(/events are immutable/) { Event.where(id: alone.id).update_all(device_id: kept.id) }
    assert_refused(/events are immutable/) { Event.where(id: event.id).update_all(device_id: nil) }
    assert_raises(ActiveRecord::DeleteRestrictionError) { kept.destroy }
  end

  test "the database lets no event name a phone that is not there" do
    foreign = ApplicationRecord.connection.foreign_keys(:events).find { it.column == "device_id" }
    assert_equal [ "devices", nil ], [ foreign&.to_table, foreign&.on_delete ]
    assert ApplicationRecord.connection.index_exists?(:events, :device_id)
  end

  private
    SAID = { presence: "owner", actor_kind: "owner", occurred_on: Date.new(2026, 12, 29) }.freeze

    def row = { status: "autorizado", name: "Celular da bancada", kind: "iphone", session_digest: SESSION, session_ends_at: 30.days.from_now }

    # Past the model, which would refuse some of these first.
    def phone(**columns) = Device.new(**row, **columns).tap { it.save!(validate: false) }
    def pairing(**columns) = Device.new(code_digest: CODE, code_ends_at: 2.minutes.from_now, **columns).tap { it.save!(validate: false) }

    def assert_refused(message, &)
      error = assert_raises(ActiveRecord::StatementInvalid) { ApplicationRecord.transaction(requires_new: true, &) }
      assert_match message, error.message
    end
end

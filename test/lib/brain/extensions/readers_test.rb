require "test_helper"

# What an extension reads of the Core for a plan of the owner's time (P6-02b, spec/11 §3): his tasks, his shifts and the last
# reading of a kind of source, each frozen and none of them written.
class Brain::Extensions::ReadersTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "reads the owner's tasks he can work on now, and any task by its code" do
    assert_equal %w[ TASK-0901 TASK-0908 ], Brain::Extensions::Tasks.to_do.map(&:code)

    found = Brain::Extensions::Tasks.find([ "TASK-0902", "TASK-0906", "TASK-0404", nil ])
    assert_equal({ "TASK-0902" => [ "bloqueada", true ], "TASK-0906" => [ "fechada", false ] }, found.transform_values { [ it.status, it.open ] })
    assert found.values.all?(&:frozen?)
  end

  test "reads every shift, one past midnight as such" do
    shifts = Brain::Extensions::Shifts.all

    assert_equal Shift.count, shifts.size
    assert_equal Shift.all.count { it.end_time <= it.start_time }, shifts.count(&:overnight?)
  end

  test "reads the newest snapshot of each source that is on, whoever took it, and never one he discarded" do
    listed "gcal", "gcal-equipe"
    listed "gcal-feriados", enabled: false
    snapshot "gcal", "antiga"
    travel 1.hour
    kept = snapshot("gcal", "nova")
    team = snapshot("gcal-equipe", "da equipe")
    travel 1.hour
    snapshot("gcal-feriados", "desligada")
    acting_as(:owner) { snapshot("gcal", "descartada").discard(reason: "agenda errada") }

    assert_equal [ [ kept.code, "nova" ], [ team.code, "da equipe" ] ], readings.map { [ it.code, it.text.strip ] }.sort
    assert_empty Brain::Extensions::Sources.latest_readings("slack-que-ninguem-leu")
  end

  test "reads one an agent took by itself while no source has a newer one" do
    snapshot "gcal-semana", "solta"
    assert_equal %w[ solta ], readings.map { it.text.strip }

    travel 1.hour
    listed "gcal"
    snapshot "gcal", "da fonte"
    assert_equal [ "da fonte" ], readings.map { it.text.strip }
  end

  test "says a snapshot whose file is gone has no text" do
    original = snapshot("gcal-semana", "solta")
    File.delete(ActiveStorage::Blob.service.path_for(original.file.key))

    assert_equal [ nil ], readings.map(&:text)
  end

  private
    def readings = Brain::Extensions::Sources.latest_readings("gcal")
    def snapshot(key, content) = acting_as(:agent) { Original.snapshot(key:, content:, source: key) }

    def listed(*keys, enabled: true)
      keys.each { Source.new(kind: "gcal", key: it, enabled:).save!(validate: false) }
    end
end

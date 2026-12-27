require "test_helper"

# The plan as a file his calendar imports (P6-02d, J-01, RFC 5545): the blocks still ahead, each with Brain's mark, made with no
# agent and no door, and a title is a value of the file, never a line of it.
class Focus::CalendarFileTest < ActiveSupport::TestCase
  include MachineZone

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    acting_as(:owner) { extensions(:focus).turn_on }
    Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
  end

  test "has each block still ahead as an event of its own, with the task's code and Brain's mark" do
    events = read(file)

    assert_equal [ %w[ 20261215T010000Z 20261215T023000Z ], %w[ 20261215T110000Z 20261215T113000Z ], %w[ 20261215T114500Z 20261215T131500Z ] ], events.map { it.values_at("DTSTART", "DTEND") }
    assert_equal [ "focus-0001-1@brain", "focus-0001-2@brain", "focus-0001-3@brain" ], events.pluck("UID")
    assert_equal [ "Foco: #{tasks(:forno).title}", "PRIVATE" ], events.last.values_at("SUMMARY", "CLASS")
    code, mark = events.last["DESCRIPTION"].lines(chomp: true)
    assert_equal "TASK-0901", code
    assert_equal "FOCUS-0001", Brain::Extensions::Calendar.own?(title: events.last["SUMMARY"], description: mark, from: Time.utc(2026, 12, 15, 11, 45), to: Time.utc(2026, 12, 15, 13, 15))
  end

  test "leaves out what has begun, and has nothing once all of it has" do
    plan
    travel_to Time.utc(2026, 12, 15, 11, 10)
    assert_equal %w[ focus-0001-3@brain ], read(file).pluck("UID")

    travel_to Time.utc(2026, 12, 15, 11, 45)
    assert_not file.any?
    assert_equal [ nil, nil, 0 ], Focus::ShowFile.call({}).values_at("name", "content", "events")
  end

  test "keeps a title that looks like the file's own lines a title, and each line within 75 bytes" do
    [ "Pão; de, queijo\\ \"bom\"\r\nEND:VEVENT\nBEGIN:VEVENT", "Ç" * 190, "a\u2028b\u2029c\u0085d\u202Ee", "😀" * 60 ].each do |title|
      tasks(:forno).update_columns(title:)
      text = file.to_s
      event = read(file).last

      assert_equal "Foco: #{title.gsub(/\p{C}/, " ").squish}", event["SUMMARY"], title.inspect
      assert_equal 3, text.scan(/^BEGIN:VEVENT\r$/).size
      assert text.split("\r\n").all? { it.bytesize <= 75 && it.valid_encoding? }
      assert_no_match(/(?<!\r)\n|\r(?!\n)/, text)
    end
  end

  test "a block he moves keeps its event, and one of a task that is gone still has a name" do
    acting_as(:owner) { plan.move(3, seal: plan.digest, starts_at: Current.zone.parse("2026-12-15 10:00"), ends_at: Current.zone.parse("2026-12-15 11:00")) }
    moved = read(file).last

    assert_equal %w[ focus-0001-3@brain 20261215T130000Z ], moved.values_at("UID", "DTSTART")
    assert_equal "Foco: TASK-0901", Focus::Entry.new("FOCUS-0001", plan.blocks.last, nil, Current.zone).title
  end

  test "is there with no agent and the door shut, and records nothing" do
    plan
    assert_no_difference [ -> { Event.count }, -> { EgressEntry.count }, -> { Run.count } ] do
      %i[ owner agent unattended ].each { |who| assert_equal 3, acting_as(who) { Focus::ShowFile.call("plan" => "FOCUS-0001") }["events"], who }
    end
    assert_not DoorSetting.of([ "focus" ]).first.open?
    assert_raises(ActiveRecord::RecordNotFound) { Focus::ShowFile.call("plan" => "FOCUS-0404") }
  end

  private
    def plan = @plan ||= acting_as(:owner) { Focus::Plan.make }
    def file = Focus::CalendarFile.new(plan)

    # The file as a calendar reads it: lines unfolded, values unescaped.
    def read(file)
      file.to_s.gsub("\r\n ", "").scan(/^BEGIN:VEVENT\r\n(.*?)^END:VEVENT\r\n/m).flatten.map do |body|
        body.split("\r\n").to_h { it.split(":", 2) }.transform_values { |value| value.gsub(/\\(.)/) { $1 == "n" ? "\n" : $1 } }
      end
    end
end

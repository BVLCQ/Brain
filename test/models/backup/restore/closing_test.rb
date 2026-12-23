require "test_helper"

# What he closed stays closed (P6-05c, ADR-0025 item 25): a door, Auto-sync, a source, an extension, memory, developer mode, an
# agent's token and a door's approval, by one rule, at the first start after a restore and after the way back. The Brain of this
# process is the one that comes; the one that leaves is in a file.
class Backup::Restore::ClosingTest < ActiveSupport::TestCase
  include Restoring

  # Each opened in the Brain both come from, and how he closes it in the one that leaves.
  OPENINGS = {
    "door:exports" => [ -> { door("exports").turn_on }, -> { door("exports").turn_off } ],
    "door:backup" => [ -> { door("backup").turn_on }, -> { door("backup").turn_off } ],
    "auto_sync" => [ -> { Preference.current.change_auto_sync(enabled: true) }, -> { Preference.current.change_auto_sync(enabled: false) } ],
    "developer_mode" => [ -> { Preference.current.turn_on_developer_mode(typed: "ok") }, -> { Preference.current.turn_off_developer_mode } ],
    "extension:processes" => [ -> { Extension.turn_on("processes") }, -> { Extension.find_by!(name: "processes").turn_off } ],
    "source:slack/padaria" => [ -> { Source.add(kind: "slack", key: "padaria") }, -> { Source.find_by!(key: "padaria").revise(enabled: false) } ],
    "extension:hindsight" => [ -> { Extension.turn_on("hindsight") }, -> { Extension.find_by!(name: "hindsight").turn_off } ]
  }.freeze

  def self.door(name) = DoorSetting.of([ name ]).first

  setup do
    in_person { OPENINGS.each_value { |open, _| self.class.class_exec(&open) } }
    @token = in_person { AccessToken.issue(name: "agente-demo", scopes: %w[ read write ]) }
  end

  test "keeps closed what was closed after the copy, each by itself, and says which; the rest comes as it was" do
    OPENINGS.each do |key, (_, close)|
      left = another_brain { in_person { self.class.class_exec(&close) } }
      going_live(left) do |closed|
        assert_includes closed.keys, key
        assert_empty closed.keys - [ key, *("memory" if key == "extension:hindsight") ], key
        assert_not_includes open_now, key
      end
    end
  end

  test "closes nothing when he closed nothing, and nothing of what the one that left does not know" do
    going_live(another_brain) { |closed| assert_empty closed }
    in_person { AccessToken.issue(name: "outro-agente", scopes: %w[ read ]) }
    going_live(another_brain { AccessToken.find_by!(name: "outro-agente").delete }) { |closed| assert_empty closed }
  end

  test "keeps a revoked token revoked, by its bytes and not its id, and never writes its digest" do
    left = another_brain { in_person { @token.revoke } }
    going_live(left) do |closed|
      assert_equal [ "agente-demo" ], closed.values
      assert_nil AccessToken.authenticate(@token.token)
      assert_not_includes Event.last.particulars.to_json, @token.token_digest
    end
  end

  test "keeps closed a narrowed schedule and a source taken off" do
    { "auto_sync" => [ -> { Preference.current.add_auto_sync_time("06:00") }, -> { Preference.current.remove_auto_sync_time("06:00") } ],
      "source:slack/padaria" => [ -> { }, -> { Source.find_by!(key: "padaria").remove } ] }.each do |key, (before, narrow)|
      in_person { instance_exec(&before) }
      going_live(another_brain { in_person { instance_exec(&narrow) } }) { |closed| assert_equal [ key ], closed.keys }
    end
  end

  test "keeps the copies' own folder and hours as he last set them, the consent to the folder with them" do
    nova = @workspace.join("nova").tap(&:mkpath)
    left = another_brain { in_person { Preference.current.arrange_backup({ "folder" => nova.to_s, "weekday" => 3, "time" => "05:00", "keep" => 12 }) } }
    going_live(left) do |closed|
      assert_equal [ Backup::Restore::Closing::SETTINGS ], closed.keys
      assert_equal [ nova.to_s, 3, "05:00", 12 ], Backup::Settings.current.then { [ it.folder, it.weekday, it.time, it.keep ] }
      assert Backup.weekly?
      assert_empty Backup::Restore::Closing.standing, "nothing was turned off"
    end

    synced = @workspace.join("Library/CloudStorage/GoogleDrive-demo").tap(&:mkpath)
    left = another_brain { in_person { choose synced } }
    going_live(left) { assert_not Backup.weekly?, "a folder that uploads asks for his yes again" }
  end

  test "starts nothing for a memory turned off since: the watch over the services finds it off" do
    left = another_brain { in_person { Extension.find_by!(name: "hindsight").turn_off } }
    memory_on = -> { Services::Watch.new(Memory::Runtime.new).send(:memory_on?) }
    assert memory_on.call
    going_live(left) do
      assert_not memory_on.call
      assert_no_difference(-> { Run.count }) { Services::WatchJob.perform_now }
    end
  end

  test "closes memory that would reach further than it did, by the switch he has for it" do
    wide = { mode: "full", providers: { "llm" => "openai" }, consents: { "llm" => { "provider" => "openai", "at" => Time.current.iso8601 } } }
    setup = MemorySetup.create!(**wide)
    left = another_brain do
      setup.update!(mode: "embed", providers: {})
      in_person { setup.send(:track_event, :changed, particulars: {}) }
    end
    going_live(left) do |closed|
      assert_equal %w[ memory ], closed.keys
      assert_nil Memory.provider
      assert_no_enqueued_jobs(only: Memory::SyncJob) { Memory::Sync.request_later }
    end
  end

  # T turned a door off; A, of before the door, takes its place; then B, of when it was on, does.
  test "a later restore still knows what the Brain before the last one had closed, and the way back gives back what was open" do
    of_when_on = another_brain
    today = another_brain { in_person { self.class.door("exports").turn_off; self.class.door("focus").turn_on } }
    self.class.door("exports").delete
    going_live(today) { @before_the_door = another_brain }

    words = Backup::Restore::Side.at(@before_the_door) { |left| Backup::Restore::Side.at(of_when_on) { |back| left.last_words(since: left.parted_from(back)) } }
    Backup::Restore::Side.at(of_when_on) { assert_equal [ "door:exports" ], Backup::Restore::Closing.of(it, words).keys }
    Backup::Restore::Side.at(today) { assert_empty Backup::Restore::Closing.of(it, words), "focus, turned on since, is on again" }
  end

  test "closes all of it when the Brain that left cannot be read, and raises with nothing half closed when it cannot close" do
    going_live(nil) { assert_empty open_now }

    before = open_now
    source = Source.find_by!(key: "padaria").tap { it.update_columns(kind: "outro") }
    assert_raises(ActiveRecord::RecordInvalid) { Backup::Restore::Closing.settle(switched_from(nil)) }
    Backup::Restore.job.start({})
    Backup::Restore.job.update { it.merge!("journal" => "current_swapped") }
    waiting = Run.create!(kind: "backup", status: "na-fila", presence: "owner", actor_kind: "owner")
    assert_raises(ActiveRecord::RecordInvalid) { Backup::Restore.arrive }
    assert_equal "na-fila", waiting.reload.status, "the first start does all of it or none"
    source.update_columns(kind: "slack")
    assert_equal before, open_now
  end

  test "runs at the first start, with what closes the runs that waited, and once" do
    Backup::Restore.job.start({})
    left = another_brain { in_person { self.class.door("exports").turn_off } }
    switched_from(left, id: Backup::Restore.job.read["id"])
    Backup::Restore.arrive
    assert_includes open_now, "door:exports", "never on today's own, with nothing switched"

    Backup::Restore.job.update { it.merge!("journal" => "current_swapped") }
    2.times { Backup::Restore.arrive }
    assert_equal [ "door:exports" ], Event.where(action: Backup::Restore::Closing::ACTION).sole.particulars["closed"].keys
    assert_not_includes open_now, "door:exports"
  end

  test "does it once for each restore that went live, so what he turns on again stays on" do
    state = switched_from(another_brain { in_person { self.class.door("exports").turn_off } })
    Backup::Restore::Closing.settle(state)
    in_person { self.class.door("exports").turn_on }
    [ state, state.merge("id" => "outra", "status" => "failed"), state.merge("id" => "outra", "journal" => "storage_swapped"), state.merge("id" => "outra", "settled" => true), nil ].each do |again|
      assert_no_difference(-> { Event.count }) { Backup::Restore::Closing.settle(again) }
    end
    assert_includes open_now, "door:exports"
  end

  test "says the weekly copy is off as he left it, not by another's hand; and only the system closes this way" do
    going_live(another_brain { in_person { self.class.door("backup").turn_off } }) { assert_not Backup::Standing.new.turned_off_by_another? }
    acting_as(:agent) do
      assert_raises(Brain::Error::GateRequired) { Preference.current.stand_auto_sync_down(source: "x") }
      assert_raises(Brain::Error::GateRequired) { Source.find_by!(key: "padaria").stand_down(source: "x") }
      assert_raises(Brain::Error::ForbiddenPresence) { Preference.current.keep_backup({}, source: "x") }
    end
  end

  private
    def open_now = Backup::Restore::Side.live.open.keys - [ Backup::Restore::Closing::SETTINGS ]

    # The first start on this Brain, after one that left; then as it was.
    def going_live(left)
      ApplicationRecord.transaction(requires_new: true) do
        Backup::Restore::Closing.settle(switched_from(left))
        yield Backup::Restore::Closing.last.particulars["closed"]
        raise ActiveRecord::Rollback
      end
    end
end

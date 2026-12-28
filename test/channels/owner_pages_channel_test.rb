require "test_helper"
require "support/disk_fixtures"

# What a page missed (E-13, spec/04 §7), asked on the owner's stream against the last event the page was drawn with.
class OwnerPagesChannelTest < ActionCable::Channel::TestCase
  include DiskFixtures

  STREAM = Event::Broadcastable::STREAM

  setup do
    acting_as(:owner) { tasks(:forno).park }
    Current.recorded_event_ids.clear # another request's
    subscribe signed_stream_name: Turbo::StreamsChannel.signed_stream_name(STREAM)
  end

  test "streams what the server signed, and refuses a name it did not" do
    assert subscription.confirmed?
    assert_has_stream STREAM.to_s

    [ nil, STREAM.to_s, Turbo::StreamsChannel.signed_stream_name(STREAM).reverse ].each do |name|
      subscribe signed_stream_name: name
      assert subscription.rejected?, name.inspect
    end
  end

  test "says nothing to a page that missed nothing" do
    assert_empty told(Event.last_heard)
  end

  test "tells the page to refresh, once, whatever was committed since" do
    seen = Event.last_heard
    acting_as(:owner) { [ "Separar as formas de panetone", "Trocar a borracha da porta da câmara fria" ].each { Task.open(title: it) } }

    assert_equal [ %(<turbo-stream action="refresh"></turbo-stream>) ], told(seen)
    assert_empty told(Event.last_heard)
  end

  test "counts the events of a bulk write, which send nothing" do
    seen = Event.last_heard
    assert_empty capture_turbo_stream_broadcasts(STREAM) { history("task_opened", actor_kind: "import") }

    assert_equal 1, told(seen).size
  end

  test "leaves the journal of a job's steps out, as the drawer does" do
    seen = Event.last_heard
    Event::Broadcastable::QUIET.each { history(it) }

    assert_empty told(seen)
  end

  test "tells a page drawn before a restore, whose ids go back and meet the same number again" do
    older = Event.last_heard
    first, seen = nil
    Event.transaction(requires_new: true) do
      first, seen = history("task_opened").id, Event.last_heard
      raise ActiveRecord::Rollback
    end

    assert_equal older, Event.last_heard
    assert_equal 1, told(seen).size, "an older database"

    travel 1.minute
    assert_equal first, history("task_closed").id
    assert_equal 1, told(seen).size, "the same number, of another event"
  end

  test "tells a page that says nothing, or something else" do
    assert_equal [ 1, 1, 1 ], [ nil, "", [ "x" ] ].map { told(it).size }
  end

  test "a page drawn while something was committed counts it as not seen" do
    just_before(Nav, :entries) { history("task_opened").then { |event| Current.recorded_event_ids.delete(event.id) } }

    assert_equal 1, told(Shell.new(path: "/tarefas").seen).size
  end

  test "a page drawn by the request that recorded an event has it, and not the one another wrote meanwhile" do
    shell = Shell.new(path: "/tarefas")
    acting_as(:owner) { tasks(:forno).unpark }
    assert_empty told(shell.seen)

    shell = Shell.new(path: "/tarefas")
    history("task_opened")
    Current.recorded_event_ids.pop
    history("task_closed")
    assert_equal 1, told(shell.seen).size
  end

  # SQLite gives the number of a row rolled back to the next one, whoever writes it.
  test "a request's own events leave out one that was rolled back, whose number another's takes" do
    shell = Shell.new(path: "/tarefas")
    mine = nil
    Event.transaction(requires_new: true) do
      mine = history("task_opened").id
      raise ActiveRecord::Rollback
    end
    assert_empty Current.recorded_event_ids

    assert_equal mine, history("task_closed").id
    Current.recorded_event_ids.pop # another's
    assert_equal 1, told(shell.seen).size
  end

  private
    def told(seen)
      before = transmissions.size
      perform :catch_up, seen: seen
      transmissions.drop(before)
    end

    def history(action, actor_kind: "system")
      Event.create!(action:, actor_kind:, presence: "system", occurred_on: Current.today)
    end
end

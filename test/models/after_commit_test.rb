require "test_helper"

# What runs once a change is committed never fails the change (config/initializers/after_commit.rb, apps/brain #109): on a
# full disk the search index failed after the row, the command was answered as refused, and pressing again recorded the
# same decision twice.
class AfterCommitTest < ActiveSupport::TestCase
  include DiskFixtures

  test "an index that fails leaves the change recorded and answered, says so in the log, and names no text of it" do
    just_before(ActiveSearch::IndexingCallbacks, :after_commit) { |record| raise Errno::ENOSPC, "/casa/dono-demo/segredo.txt" if record }

    log = logged { @decision = decide("Fornada de sábado") }

    assert @decision.persisted?
    assert_equal 1, Decision.where(title: "Fornada de sábado").count
    assert_match(/After the commit, Decision ##{@decision.id} \(Errno::ENOSPC\): the change is recorded/, log)
    assert_no_match(/segredo|Fornada/, log)
    assert_equal [ Errno::ENOSPC ], take_after_commit_errors.map(&:class)
  end

  test "names in the log what was behind an error that wraps another" do
    just_before(ActiveSearch::IndexingCallbacks, :after_commit) do |*|
      raise SQLite3::FullException, "database or disk is full"
    rescue SQLite3::FullException
      raise ActiveSearch::AdapterError, "Sqlite request failed"
    end

    assert_match(/\(ActiveSearch::AdapterError, SQLite3::FullException\)/, logged { decide("Outra fornada") })
    take_after_commit_errors
  end

  test "one that fails does not keep the others from running: the index after the memory, a block after a record" do
    ran = []
    just_before(Memory::Sync, :request_later) { |*| raise Errno::ENOSPC }

    ApplicationRecord.transaction do
      ApplicationRecord.current_transaction.after_commit { raise Errno::ENOSPC }
      ApplicationRecord.current_transaction.after_commit { ran << :second }
      @decision = decide("Trocar a farinha")
    end

    assert_equal [ :second ], ran
    assert Search::Record.exists?(searchable_type: "Decision", searchable_id: @decision.id)
    assert_equal 2, take_after_commit_errors.size
  end

  test "a job that cannot be asked for, or a live update that cannot go out, fails no change" do
    just_before(Turbo::StreamsChannel, :broadcast_stream_to) { |*| raise Errno::ENOSPC }
    just_before(Run::ExecutionJob, :perform_later) { |*| raise SQLite3::FullException, "database or disk is full" }

    run = acting_as(:owner) { Run.start(:demo) }

    assert_equal Run::STATUSES[:queued], run.reload.status
    assert_equal [ Errno::ENOSPC, SQLite3::FullException ], take_after_commit_errors.map(&:class).sort_by(&:name)
  end

  test "what fails before the commit still fails the change" do
    just_before(Event, :new) { |*| raise Errno::ENOSPC }

    assert_no_difference -> { Decision.count } do
      assert_raises(Errno::ENOSPC) { ApplicationRecord.transaction(requires_new: true) { decide("Nada disto fica") } }
    end
  end

  private
    def decide(title)
      acting_as(:owner) { Decision.make(title:, decided_by: "eu") }
    end

    def logged
      before, io = Rails.logger, StringIO.new
      Rails.logger = ActiveSupport::Logger.new(io)
      yield
      io.string
    ensure
      Rails.logger = before
    end
end

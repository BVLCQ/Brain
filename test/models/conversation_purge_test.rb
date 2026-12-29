require "test_helper"

# P-14 on disk: a purged conversation's text is not left in the database file or its write-ahead log. SQLite keeps the
# bytes of deleted rows, and the old images of updated ones, in free space and in the log unless they are written with
# `secure_delete` on and the log is checkpointed. The primary database runs with it always on (config/database.yml), and
# the purge truncates the log. It runs outside a transaction here, as the purge job does, in a scratch database of its
# own made with the test database's own config, pragmas included (the test database's transaction would keep the log
# from being checkpointed). Neighbours share the target's pages, before and after it, as on a real install.
class ConversationPurgeTest < ActiveSupport::TestCase
  include MachineZone, ActiveJob::TestHelper
  self.use_transactional_tests = false

  QUESTION = "fermento-secreto-demo-7c2e conferido?"
  FOLLOW_UP = "e-o-sal-secreto-demo-91af?"
  TITLE = "titulo-secreto-demo-4b1d"
  ANSWER = "resposta-secreta-demo-3e8c do forno"
  FOLLOW_UP_ANSWER = "resposta-secreta-demo-6d1f do sal"
  NEIGHBOUR_ANSWER = "resposta-vizinha-demo-0c4e do forno"
  SECRETS = [ QUESTION, FOLLOW_UP, TITLE, ANSWER, FOLLOW_UP_ANSWER ].freeze
  BEFORE = "vizinha-antes-demo-55d0 do forno?"
  AFTER = "vizinha-depois-demo-a7b2 do forno?"

  # The real router, with one memory excerpt beside its legs as a bank would give it, so the answer holds text of its own.
  ExcerptRouter = Data.define(:excerpt) do
    def recall(question)
      recall = Memory::Router.new.recall(question)
      part = Memory::Recall::Part.new(leg: "memory", code: "SRC-0001", label: "[doc]", excerpt:)
      Memory::Recall.new(parts: [ part ], legs: recall.legs.merge("memory" => "answered"), question: recall.question)
    end
  end

  setup do
    @connected = ActiveRecord::Base.connection_db_config
    @scratch = Rails.root.join("tmp/conversation_purge_test-#{Process.pid}.sqlite3")
    ScratchDatabase.remove(@scratch)
    ActiveRecord::Base.establish_connection(@connected.configuration_hash.merge(database: @scratch.to_s, timeout: 100))
    ActiveRecord::Schema.verbose = false
    silence_stream($stdout) { load Rails.root.join("db/schema.rb") }
  end

  teardown do
    @reader&.close
    ActiveRecord::Base.establish_connection(@connected)
    ScratchDatabase.remove(@scratch)
  end

  test "leaves no byte of a purged conversation's text in the database file or its log" do
    target = converse
    assert_equal 1, ActiveRecord::Base.connection.select_value("PRAGMA secure_delete"), "the scratch database has the primary's pragmas"

    acting_as(:owner) { target.discard }
    travel Conversation::UNDO_WINDOW + 1.second
    perform_enqueued_jobs(only: Conversation::PurgeJob)

    assert_not Conversation.exists?(target.id)
    # With no reader, the purge's own checkpoint is not busy: nothing is left for the job.
    assert_no_enqueued_jobs only: Conversation::TruncateLogJob
    assert_gone
  end

  test "truncates the log once the reader that held it up lets go" do
    target = converse
    acting_as(:owner) { target.discard }
    travel Conversation::UNDO_WINDOW + 1.second

    @reader = SQLite3::Database.new(@scratch.to_s)
    @reader.execute("BEGIN")
    @reader.execute("SELECT COUNT(*) FROM conversations")
    assert_enqueued_with(job: Conversation::TruncateLogJob) { acting_as(:system) { target.purge_now } }
    assert_not Conversation.exists?(target.id)

    @reader.execute("COMMIT")
    perform_enqueued_jobs(only: Conversation::TruncateLogJob)
    # Once the reader let go, the job's checkpoint is not busy, so it is not tried again.
    assert_no_enqueued_jobs only: Conversation::TruncateLogJob
    assert_gone
  end

  private
    # The target, asked, followed up and renamed between two neighbours, all on disk.
    def converse
      neighbour = ExcerptRouter.new(NEIGHBOUR_ANSWER)
      acting_as(:owner) { Conversation.ask(BEFORE, router: neighbour) }
      target = acting_as(:owner) { Conversation.ask(QUESTION, router: ExcerptRouter.new(ANSWER)) }.conversation
      acting_as(:owner) { Conversation.ask(FOLLOW_UP, conversation: target, router: ExcerptRouter.new(FOLLOW_UP_ANSWER)) }
      acting_as(:owner) { target.rename(TITLE) }
      acting_as(:owner) { Conversation.ask(AFTER, router: neighbour) }
      ActiveRecord::Base.connection.execute("PRAGMA wal_checkpoint(TRUNCATE)")

      [ *SECRETS, BEFORE, AFTER, NEIGHBOUR_ANSWER ].each { assert_not_empty files_holding(it), "#{it} on disk before the purge" }
      target
    end

    def assert_gone
      [ *SECRETS, "secreto-demo", "secreta-demo" ].each { assert_empty files_holding(it), "#{it} left on disk" }
      [ BEFORE, AFTER, NEIGHBOUR_ANSWER ].each { assert_not_empty files_holding(it), "#{it}: the neighbours stay, so the search reads the right file" }
      assert_equal 2, Conversation.count
    end

    # The database's files (the file, its log and the log's index) whose bytes hold the text: their names, never their
    # bytes, so a failure says where the text was left.
    def files_holding(text)
      ScratchDatabase.files(@scratch).select { File.binread(it).include?(text.b) }.map { File.basename(it) }
    end

    def silence_stream(stream)
      old = stream.dup
      stream.reopen(File::NULL)
      yield
    ensure
      stream.reopen(old)
    end
end

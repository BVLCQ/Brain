require "test_helper"

# What is saved can be found, or Saúde says how many records cannot and puts it right (issue #112). The kills and the full disk
# are of a Brain in a process of its own, with a record of the Core's and one of an extension's.
class Search::RepairTest < ActiveSupport::TestCase
  include ChildBrain, DiskFixtures, TaskTestHelper

  # The test extension with a record type that is searched, as the first official one to join will have.
  BRAIN = <<~'RUBY'
    require Rails.root.join("test/support/test_extension")
    # Its table and its records stay from one process to the next.
    Extension.where(name: "batches").delete_all
    kept = ApplicationRecord.connection.table_exists?(:batches_batches)
    Object.new.extend(TestExtension).tap do |test|
      test.define_singleton_method(:create_batches_table) { } if kept
      test.load_test_extension
      test.turn_on_test_extension
    end
    Batches::Batch.class_eval do
      has_search index: :searchable, async: false, serializer: :search_document
      def search_document = { code:, title:, content: nil }
    end
    owner = ->(&act) { Current.set(presence: "owner", &act) }
    save = { "decision" => -> { owner.() { Decision.make(title: "Trocar a farinhazul", decided_by: "eu") } },
      "batch" => -> { owner.() { Batches::Batch.create!(code: "BATCH-0077", title: "Fornada farinhazul") } } }
    found = -> { Search::Query.new("farinhazul").records.map { it.class.name }.sort }
    say = ->(**result) { puts "RESULT#{JSON.generate(result)}" }
  RUBY

  # Fixtures are written with no callbacks: the first repair is what puts them in.
  WHOLE = "Search::RepairJob.perform_now; say.(level: Health::Checks.search.level)"

  CUT = <<~'RUBY'
    ActiveSearch::IndexingCallbacks.singleton_class.prepend(Module.new { def after_commit(*) = ENV["CUT"] == "kill" ? (Process.kill(:KILL, Process.pid) && sleep) : raise(SQLite3::FullException, "database or disk is full") })
    save.fetch(ENV.fetch("KIND")).()
    say.(answered: true)
  RUBY

  FOUND_AGAIN = <<~'RUBY'
    check, doubt, before = Health::Checks.search, Search::Query.new("farinhazul").doubt, found.()
    fixed = owner.() { Health::Report.run.fix("search") }.last
    say.(level: check.level, cause: check.cause, doubt:, before:, after: found.(), counts: fixed.particulars, now: Health::Checks.search.level,
      again: owner.() { Health::Fix[:search].run(Health::Checks.machine) },
      off: (Extension.find_by!(name: "batches").update_columns(enabled: false) && Search.models.map(&:name)) - Search::MODELS)
  RUBY

  { "a full disk" => "full", "a kill" => "kill" }.each do |what, cut|
    test "finds again a decision and an extension's record whose entry #{what} left unwritten, after saying how many there are" do
      assert_equal "ok", child_result(BRAIN + WHOLE)["level"]
      %w[ decision batch ].each do |kind|
        out, status = run_child(BRAIN + CUT, "CUT" => cut, "KIND" => kind)
        cut == "kill" ? assert_equal(Signal.list["KILL"], status.termsig, out) : assert_includes(out, %(RESULT{"answered":true}))
      end

      result = child_result(BRAIN + FOUND_AGAIN)
      assert_equal [ "aviso", [] ], result.values_at("level", "before")
      assert_match(/\A2 registros estão salvos, mas a busca não os encontra/, result["cause"])
      assert_match(/\A2 registros salvos estão fora da busca/, result["doubt"])
      assert_equal %w[ Batches::Batch Decision ], result["after"]
      assert_equal({ "written" => 2, "removed" => 0, "check" => "search" }, result["counts"])
      assert_equal [], result["off"], "nothing of an extension that is off runs"
      assert_equal [ "ok", nil ], result.values_at("now", "again"), "nothing is left to put right, and nothing is recorded"
    end
  end

  test "goes on from where a repair was killed, and the day's job records the rest once" do
    halfway = <<~'RUBY'
      Search.singleton_class.prepend(Module.new { def write_again(*) = ($batches = $batches.to_i + 1) > 2 ? (Process.kill(:KILL, Process.pid) && sleep) : super })
      Search.repair
    RUBY
    out, status = run_child(BRAIN + halfway)
    assert_equal Signal.list["KILL"], status.termsig, out

    result = child_result(BRAIN + <<~'RUBY')
      left, written = Search::Standing.new.out, Search::Record.count
      2.times { Search::RepairJob.perform_now }
      say.(left:, written:, event: Event.where(action: "health_search_repaired").sole.then { [ it.presence, it.particulars["written"] ] }, now: Search::Standing.new.out)
    RUBY
    assert_operator result["written"], :>, 0
    assert_operator result["left"], :>, 0
    assert_equal [ [ "system", result["left"] ], 0 ], result.values_at("event", "now")
  end

  test "never writes over a save made between its look and its write" do
    task = tasks(:forno)
    Search.repair
    Search.index.remove(task)
    save = -> { just_before(ApplicationRecord, :transaction) { |*| task.update_columns(title: "Trocar a chaminé") } }
    looked = ->(*) { just_before(Search::Standing, :wrong) { |model, *| model == Task ? just_after(Search::Standing, :wrong) { |*| save.() } : looked.() } }
    looked.()

    Search.repair
    assert_equal "Trocar a chaminé", text_of(task)
  end

  test "tells an old text from a new one, a text with no entry, and leaves alone what is right" do
    Search.repair
    assert_equal({ written: 0, removed: 0 }, Search.repair)

    sql "UPDATE search_records_fts SET title = 'antigo' WHERE rowid = #{entry_of(tasks(:forno)).id}"
    sql "DELETE FROM search_records_fts WHERE rowid = #{entry_of(decisions(:vespera_natal)).id}"
    Search.index.add(Win.new(id: 987_654, title: "Ganho que não existe", code: "WIN-9999"))
    Task.where(id: tasks(:forno).id).update_all(updated_at: Time.current)
    Decision.update_all(updated_at: 1.year.ago)

    standing = Search::Standing.new
    assert_equal [ 2, 1 ], [ standing.out, standing.leftovers ]
    assert_equal({ written: 2, removed: 1 }, Search.repair)
    assert_equal [ 0, 0 ], Search::Standing.new.then { [ it.out, it.leftovers ] }
  end

  test "counts an old text of the last week alone, which the day's repair finds however old it is" do
    Search.repair
    sql "UPDATE search_records_fts SET title = 'antigo' WHERE rowid = #{entry_of(tasks(:forno)).id}"
    Task.where(id: tasks(:forno).id).update_all(updated_at: 8.days.ago)

    assert_equal 0, Search::Standing.new.out
    assert_equal 1, Search.repair[:written]
  end

  {
    "a text of it gone" => "DELETE FROM search_records_fts_content WHERE id = (SELECT MIN(id) FROM search_records)",
    "its index cut" => "DELETE FROM search_records_fts_data WHERE id > 10",
    "its index overwritten" => "UPDATE search_records_fts_data SET block = x'00FF00FF' WHERE id > 10",
    "its structure gone" => "DELETE FROM search_records_fts_data WHERE id = 10",
    "its sizes gone" => "DELETE FROM search_records_fts_docsize",
    "all of it emptied" => "DELETE FROM search_records_fts"
  }.each do |what, damage|
    test "makes the search's table again from the records: #{what}" do
      Search.repair
      whole = Search::Query.new("forno").records
      sql damage

      Search.repair(damaged: true)
      assert_equal "ok", ActiveRecord::Base.connection.select_value("PRAGMA quick_check(search_records_fts)")
      assert_equal whole, Search::Query.new("forno").records
      assert_equal 0, Search::Standing.new.out
    end
  end

  test "says that a search failed, never that there is nothing" do
    just_before(Search, :index) { |*| raise ActiveSearch::AdapterError, "malformed" }

    query = Search::Query.new("forno")
    assert_equal [ [], I18n.t("search.doubts.failed") ], [ query.records, query.doubt ]
  end

  # A word the index does not have may be answered without reading what is broken: only the count meets it.
  test "says so too when only counting what is out meets the fault" do
    Search.repair
    sql "DROP TABLE search_records_fts_docsize"

    query = Search::Query.new("xyzzy")
    assert_equal [ [], I18n.t("search.doubts.failed") ], [ query.records, query.doubt ]
  end

  test "asks nothing more of an answer that found something, or of nothing typed" do
    Search.repair
    Search.index.remove(tasks(:forno))

    assert_nil Search::Query.new("natal").doubt
    assert_nil Search::Query.new("--").doubt
    assert_equal I18n.t("search.doubts.out", count: 1), Search::Query.new("xyzzy").doubt
  end

  private
    def sql(statement) = ActiveRecord::Base.connection.execute(statement)
    def entry_of(record) = Search::Record.find_by!(searchable_type: record.class.name, searchable_id: record.id)
    def text_of(record) = ActiveRecord::Base.connection.select_value("SELECT title FROM search_records_fts WHERE rowid = #{entry_of(record).id}")
end

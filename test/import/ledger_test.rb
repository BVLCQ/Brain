require "test_helper"
require "json"
require "open3"

# Reading Brain 2's ledger (P1-20, spec/09 §2, core.read_events): "\n" is the only line break, every one of the 67 types
# has a destination, and a line that cannot be read stops the import, naming it.
class Brain2Import::LedgerTest < ActiveSupport::TestCase
  SEPARATORS = "\u2028\u2029\u0085\u000C"

  test "splits on \\n only, so U+2028, U+2029, U+0085 and U+000C stay inside the strings" do
    title = "Fornada\u2028de pão\u2029de queijo\u0085às 5h\u000Cno forno 2"
    line = JSON.generate({ "seq" => 1, "type" => "action.opened", "data" => { "title" => title } }, script_safe: false)
    assert_includes line, "\u2028", "the line keeps U+2028 raw, as Brain 2 writes it"

    ledger = Brain2Import::Ledger.new([ line, line.sub("\"seq\":1", "\"seq\":2") ].join("\n"))

    assert_equal 2, ledger.records.size
    assert_equal [ title, title ], ledger.records.map { it.dig("data", "title") }
    assert title.chars.intersect?(SEPARATORS.chars)
  end

  test "skips blank lines, as Brain 2 does" do
    ledger = Brain2Import::Ledger.new("\n#{{ "seq" => 1, "type" => "run.completed" }.to_json}\n   \n\u2028\n")

    assert_equal [ 1 ], ledger.records.map { it["seq"] }
  end

  test "stops at a line that is not JSON, naming its number" do
    error = assert_refused(:import_line_unreadable) { Brain2Import::Ledger.new("#{{ "seq" => 1 }.to_json}\n\n{\"seq\": 2,\n") }

    assert_match "linha 3", error.message
    assert_match "JSON", error.message
  end

  test "stops at a line that is JSON but not an event" do
    error = assert_refused(:import_line_unreadable) { Brain2Import::Ledger.new("[1, 2]\n") }

    assert_match "linha 1", error.message
  end

  test "stops at a line that is not UTF-8" do
    error = assert_refused(:import_line_unreadable) { Brain2Import::Ledger.new("#{{ "seq" => 1 }.to_json}\n{\"t\": \"\xFF\"}\n".b) }

    assert_match "linha 2", error.message
    assert_match "UTF-8", error.message
  end

  test "gives every one of Brain 2's 67 types a destination" do
    destinations = Brain2Import::Ledger::TYPES.values.uniq.sort

    assert_equal 67, Brain2Import::Ledger::TYPES.size
    assert_equal %w[ core history opportunities processes ], destinations
    assert_equal "history", Brain2Import::Ledger.new("").destination("type" => "message.sent"), "MSG is history only (J-02)"
    assert_equal "history", Brain2Import::Ledger.new("").destination("type" => "brain.someday"), "a newer Brain 2's type is history"
  end

  test "maps exactly the types of the pinned Brain 2" do
    brain2 = ENV["BRAIN2_DIR"] || File.expand_path("~/Github/oss/brain2")
    skip "Brain 2 checkout not present in this environment (verified in import.yml CI)" unless File.file?(File.join(brain2, "brainlib/core.py"))
    head, = Open3.capture2("git", "-C", brain2, "rev-parse", "HEAD")
    pinned = Rails.root.join("test/import/oracle/BRAIN2_COMMIT").read.strip
    skip "Brain 2 checkout is not at the pinned commit (import.yml checks out the pin)" unless head.strip == pinned

    script = "import sys, json; sys.path.insert(0, sys.argv[1]); from brainlib import schema; print(json.dumps(sorted(schema.TYPES)))"
    out, err, status = Open3.capture3("python3", "-I", "-B", "-c", script, brain2, chdir: Dir.tmpdir)
    assert status.success?, err

    assert_equal JSON.parse(out), Brain2Import::Ledger::TYPES.keys.sort
  end

  test "hands each destination its records with legacy codes read as the current ones, and history the envelope as written" do
    lines = [
      { "seq" => 1, "type" => "action.updated", "id" => "A-0002", "data" => { "blocked_by" => [ "A-1" ], "project" => "P1", "deliverable" => "P1.2" } },
      { "seq" => 2, "type" => "progress.declared", "id" => "G1", "data" => { "pct" => 40 } },
      { "seq" => 3, "type" => "process.updated", "id" => "PROC-1", "data" => { "title" => "P1 não é código aqui" } }
    ]
    ledger = Brain2Import::Ledger.new(lines.map(&:to_json).join("\n"))

    update, progress = ledger.for("core")
    assert_equal [ "TASK-0002", [ "TASK-0001" ], "PROJ-1", "PROJ-1.2" ], [ update["id"], *update["data"].values_at("blocked_by", "project", "deliverable") ]
    assert_equal "GOAL-1", progress["id"]
    process = ledger.for("processes").sole
    assert_equal [ "PROC-0001", "P1 não é código aqui" ], [ process["id"], process.dig("data", "title") ]
    assert_equal %w[ A-0002 G1 PROC-1 ], ledger.records.map { it["id"] }
    assert_equal 3, ledger.legacy_codes
  end

  private
    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end

require "test_helper"

# The throwaway process that checks a native local extension (spec/11 §8), run for real on this release, in production
# as an installed Brain runs, on a scratch data folder: it loads the bakery's fixtures and answers in its result file,
# shares no pipe and no network with Brain, and is killed with its whole group at its deadline. Each deadline here sits
# well above a real start's time, except the hang's, which is the bound under test.
class Brain::NativeExtensions::CheckTest < ActiveSupport::TestCase
  include NativeFixtures

  DEADLINE = 240

  setup { %w[ forno_painel forno_quebrado forno_meio forno_migra forno_rede forno_trava forno_neto ].each { place_native(it) } }

  test "loads a sound extension, and names what failed in one that does not, with no folder of the machine" do
    assert check("load", "forno_painel").ok?

    result = check("load", "forno_quebrado")
    assert_equal [ false, "load_failed" ], [ result.ok?, result.reason ]
    assert_match "ArgumentError: o forno não acende (forno_quebrado/lib/forno_quebrado/engine.rb:2", result.detail
    assert_no_match(/#{Regexp.escape(native_root.to_s)}|\/(?:Users|home|tmp|var|private)\//, result.detail)

    result = check("load", "forno_meio")
    assert_equal [ false, "load_failed" ], [ result.ok?, result.reason ], "an Engine that raises inside its own body"
    assert_match "ArgumentError: a estufa quebrou no meio (forno_meio/lib/forno_meio/engine.rb:6", result.detail
  end

  test "has no network: an extension that calls a host as it loads fails its check, and nothing leaves" do
    result = check("load", "forno_rede")

    assert_equal "load_failed", result.reason
    assert_match "no network", result.detail
  end

  test "kills a check that hangs at its deadline, with its group, and answers timeout" do
    result = check("load", "forno_trava", timeout: 20)

    assert_equal [ false, "timeout" ], [ result.ok?, result.reason ]
  end

  test "leaves no process behind: what an extension starts is killed with the check, and never holds Brain on a pipe" do
    pid_file = Brain::NativeExtensions.data_dir.join("neto.pid")

    result = check("load", "forno_neto", env: { "NETO_PID_FILE" => pid_file.to_s })

    assert result.ok?, result.to_h.inspect
    grandchild = pid_file.read.to_i
    assert grandchild.positive?
    # A killed grandchild that nothing reaps stays a zombie where PID 1 doesn't reap (CI's container, #277): it has
    # stopped all the same, so judge it as the updater's Liveness does.
    gone = 20.times.any? { Brain::Updater::Liveness.alive?(grandchild) ? (sleep 0.1; false) : true }
    assert gone, "the grandchild #{grandchild} still runs"
  end

  test "enable runs the extension's migrations and its smoke check, and rolls back the whole set when one fails" do
    assert check("enable", "forno_painel").ok?
    assert_equal [ "forno_painel_fornadas" ], tables.grep(/forno_/)

    result = check("enable", "forno_migra")
    assert_equal [ "migration_failed", "RuntimeError: a estufa esquentou demais" ], [ result.reason, result.detail.split(" (").first ]
    assert_equal [ "forno_painel_fornadas" ], tables.grep(/forno_/), "nothing of the failed set stays"
    assert_equal [ "20261201000000" ], versions, "only the one that passed is recorded"

    native_root.join("forno_migra/db/migrate/20261201000000_also.rb").write("class Also < ActiveRecord::Migration[8.1]\nend\n")
    result = check("enable", "forno_migra")
    assert_equal "migration_failed", result.reason
    assert_match "versions already used: 20261201000000", result.detail, "a version another one uses is refused, not taken as run"
  end

  private
    def check(mode, name, timeout: DEADLINE, env: {})
      Brain::NativeExtensions::Check.new(release: Rails.root, root: native_root, data_dir: Brain::NativeExtensions.data_dir, timeout:,
        env: { "RAILS_ENV" => "production" }.merge(env)).call(mode, name)
    end

    def database = SQLite3::Database.new(Brain::NativeExtensions.data_dir.join("storage/production.sqlite3").to_s)

    def tables = database.execute("SELECT name FROM sqlite_master WHERE type = 'table'").flatten

    def versions = database.execute("SELECT version FROM schema_migrations").flatten
end

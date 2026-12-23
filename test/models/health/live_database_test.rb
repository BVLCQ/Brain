require "test_helper"
require "open3"

# Issue #89: when SQLite refused the copy Saúde keeps before a database fix, Brain copied the live file, its -wal and its
# -shm with FileUtils.cp. POSIX locks belong to the process, so closing those plain copies dropped the locks of Active
# Record's connections; the next process that opened and closed the file folded and deleted the write-ahead log under the
# app, and what it committed next was lost. As in Brain2::OneSqliteTest, only a process of its own can hold the app's
# side of that, and only a kill shows what is really on the disk.
class Health::LiveDatabaseTest < ActiveSupport::TestCase
  # Everything the database fix does to a live database: the check, a copy SQLite makes, one it refuses (its place is a
  # link to nowhere, so SQLite cannot create it), and the rebuild.
  APP = <<~RUBY
    $stdout.sync = true
    scratch = Pathname(ENV.fetch("SCRATCH_DATABASE"))
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: scratch.to_s)
    connection = ActiveRecord::Base.lease_connection
    connection.execute("CREATE TABLE fornadas (id INTEGER PRIMARY KEY, nome TEXT)")
    connection.execute("CREATE INDEX nomes ON fornadas (nome)")
    bake = ->(count) { count.times { connection.execute("INSERT INTO fornadas (nome) VALUES ('pão de fermentação natural')") } }
    bake.(3)

    machine = Health::Machine.new
    machine.define_singleton_method(:databases) { { "primary" => scratch } }
    machine.quick_check("primary")
    machine.keep_copy("primary", Pathname("\#{scratch}-kept"))
    refused = Pathname("\#{scratch}-refused").tap(&:mkpath)
    refused.join(scratch.basename).make_symlink("/nowhere/at/all.sqlite3")
    answer = begin
      machine.keep_copy("primary", refused)
      "copied"
    rescue StandardError
      "refused"
    end
    machine.reindex("primary")
    puts answer

    $stdin.gets
    bake.(20)
    puts "committed \#{connection.select_value("SELECT COUNT(*) FROM fornadas")}"
    sleep
  RUBY

  setup { @scratch = Rails.root.join("tmp/live_database-#{Process.pid}-#{SecureRandom.hex(4)}.sqlite3") }
  teardown { FileUtils.rm_rf(Dir["#{@scratch}*"]) }

  test "keeps every committed row after a refused copy, a second process on the file and a kill" do
    seen, answer = {}, nil
    app do |input, output, pid|
      answer = output.gets&.chomp
      seen[:before] = rows(@scratch)

      input.puts
      assert_equal "committed 23", output.gets&.chomp
      seen[:committed] = rows(@scratch)

      Process.kill(:KILL, pid)
    end
    seen[:killed] = rows(@scratch)

    assert_equal({ before: 3, committed: 23, killed: 23 }, seen, "what a second process reads of the app's 3, then 23 rows")
    assert_equal [ 3, "ok" ], [ rows(kept), integrity(kept) ], "the copy SQLite made holds what was committed before it"
  end

  private
    def kept = Pathname("#{@scratch}-kept").join(@scratch.basename)

    # The app's process, driven line by line; killed whatever the test found.
    def app
      env = { "RAILS_ENV" => "test", "SCRATCH_DATABASE" => @scratch.to_s }
      Open3.popen2(env, "bin/rails", "runner", APP, chdir: Rails.root.to_s) do |input, output, process|
        Timeout.timeout(60) { yield input, output, process.pid }
      ensure
        begin
          Process.kill(:KILL, process.pid)
        rescue Errno::ESRCH
          nil
        end
      end
    end

    # This process is the second one: it opens the file, asks and closes it.
    def rows(file) = ask(file, "SELECT COUNT(*) FROM fornadas")
    def integrity(file) = ask(file, "PRAGMA integrity_check")

    def ask(file, statement)
      database = SQLite3::Database.new(file.to_s)
      database.get_first_value(statement)
    ensure
      database&.close
    end
end

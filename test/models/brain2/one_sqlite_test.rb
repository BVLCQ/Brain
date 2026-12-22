require "test_helper"
require "open3"

# Issue #74: brain_query's raw SQL ran on a second SQLite library inside the Rails process. POSIX locks belong to the
# process, so closing the second library's connection dropped the locks the gem's own held, and the next process that
# opened and closed the file folded and deleted the write-ahead log under the app: what it committed next was lost.
# Only a process of its own can hold the app's side of that, and only a kill shows what is really on the disk.
class Brain2::OneSqliteTest < ActiveSupport::TestCase
  APP = <<~RUBY
    $stdout.sync = true
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ENV.fetch("SCRATCH_DATABASE"))
    connection = ActiveRecord::Base.lease_connection
    connection.execute("CREATE TABLE fornadas (id INTEGER PRIMARY KEY, nome TEXT)")
    bake = ->(count) { count.times { connection.execute("INSERT INTO fornadas (nome) VALUES ('pão de fermentação natural')") } }
    bake.(3)
    puts "read \#{Brain2::Index.query_sql("SELECT COUNT(*) AS n FROM fornadas").sole["n"]}"
    $stdin.gets
    bake.(20)
    puts "committed \#{connection.select_value("SELECT COUNT(*) FROM fornadas")}"
    sleep
  RUBY

  setup { @scratch = Rails.root.join("tmp/one_sqlite-#{Process.pid}-#{SecureRandom.hex(4)}.sqlite3") }
  teardown { FileUtils.rm_f(Dir["#{@scratch}*"]) }

  test "keeps every committed row after a raw query, a second process on the file and a kill" do
    seen = {}
    app do |input, output, pid|
      assert_equal "read 3", output.gets&.chomp
      seen[:before] = rows

      input.puts
      assert_equal "committed 23", output.gets&.chomp
      seen[:committed] = rows

      Process.kill(:KILL, pid)
    end
    seen[:killed] = rows

    assert_equal({ before: 3, committed: 23, killed: 23 }, seen, "what a second process reads of the app's 3, then 23 rows")
  end

  private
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

    # This process is the second one: it opens the file, counts and closes it.
    def rows
      database = SQLite3::Database.new(@scratch.to_s)
      database.get_first_value("SELECT COUNT(*) FROM fornadas")
    ensure
      database&.close
    end
end

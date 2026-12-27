require "open3"
require_relative "../support/brain2_folder"

# What the import tests share. The importer writes only into a fresh database (C-08), and the test database holds the
# fixtures, so each test imports into a scratch database of its own, as DemoContentTest builds the demo, and puts the
# test database back afterwards. Brain 2 instances are written into a temporary folder outside the repository: by
# hand, from ledger lines, or by the oracle's generator when the pinned Brain 2 checkout is present (P0-03).
module ImportTestHelper
  extend ActiveSupport::Concern
  include Brain2Folder

  ORACLE_DIR = Rails.root.join("test/import/oracle")
  # The oracle's "now" (dump_state.DEFAULT_NOW): the day its derived values are computed on.
  ORACLE_NOW = "2026-12-01T12:00:00-03:00"

  included do
    self.use_transactional_tests = false

    setup do
      @connected = ActiveRecord::Base.connection_db_config
      @scratch = Rails.root.join("tmp/import_test-#{Process.pid}-#{SecureRandom.hex(4)}.sqlite3")
      ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: @scratch.to_s)
      ActiveRecord::Tasks::DatabaseTasks.load_schema(ActiveRecord::Base.connection_db_config)
      @instances = Dir.mktmpdir("brain2-instance-")
    end

    teardown do
      ActiveStorage::Blob.find_each { it.service.delete(it.key) } if ActiveStorage::Blob.table_exists?
    ensure
      ActiveRecord::Base.establish_connection(@connected)
      FileUtils.rm_f(Dir["#{@scratch}*"])
      FileUtils.rm_rf(@instances)
    end
  end

  def import(folder, as: :owner)
    acting_as(as) { Brain2Import::Import::V2.run(folder) }
  end

  def instance(lines = [], name: SecureRandom.hex(4), **files, &)
    write_brain2(File.join(@instances, name), lines, **files, &)
  end

  def look(folder) = Brain2Import::Arrival.look(folder.to_s)
  def counted(folder, what) = look(folder)[what].transform_values { it["count"] }

  # Brings it as the page does, and answers what the report counts.
  def bring(folder)
    given = nil
    acting_as(:owner) { Brain2Import::Arrival.bring(folder.to_s, fingerprint: look(folder)["fingerprint"]) { given = it } }
    given
  end

  def named(result, *rules) = rules.map { |rule| result.dig(:core, "adjusted").select { it["rule"] == rule }.map { it["record"] } }

  def brain2_checkout
    dir = ENV["BRAIN2_DIR"] || File.expand_path("~/Github/oss/brain2")
    skip "Brain 2 checkout not present in this environment (verified in import.yml CI)" unless File.file?(File.join(dir, "brainlib/core.py"))
    head, = Open3.capture2("git", "-C", dir, "rev-parse", "HEAD")
    skip "Brain 2 checkout is not at the pinned commit (import.yml checks out the pin)" unless head.strip == ORACLE_DIR.join("BRAIN2_COMMIT").read.strip
    dir
  end

  def oracle(script, *args, chdir: @instances)
    out, err, status = Open3.capture3("python3", "-I", "-B", ORACLE_DIR.join(script).to_s, *args, chdir:)
    assert status.success?, "#{script} failed: #{err}"
    out
  end

  # Brain 2 printed a history value the way Python's str() does — True, False, None, a list of single-quoted strings —
  # and Brain renders each its own way (Task::Row#pairs_of, Ruby's to_s). The oracle compares a history note after
  # this reads Brain 2's renderings as Brain's: the rendered tokens, booleans and bracketed lists only, never a word
  # inside a quoted string nor the prose of a note (read-tools-project in allowed_differences.yml).
  PYTHON_STR = { "True" => "true", "False" => "false", "None" => "" }.freeze

  module_function

  def python_str(note)
    note.gsub(/(?<![\w'"])(True|False|None)(?![\w'])/) { PYTHON_STR.fetch(Regexp.last_match(1)) }
      .gsub(/\[[^\[\]]*\]/) { it.tr("'", '"') }
  end
end

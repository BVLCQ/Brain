require "open3"

# What the import tests share. The importer writes only into a fresh database (C-08), and the test database holds the
# fixtures, so each test imports into a scratch database of its own, as DemoContentTest builds the demo, and puts the
# test database back afterwards. Brain 2 instances are written into a temporary folder outside the repository: by
# hand, from ledger lines, or by the oracle's generator when the pinned Brain 2 checkout is present (P0-03).
module ImportTestHelper
  extend ActiveSupport::Concern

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

  # A Brain 2 instance with these ledger lines (hashes are written as JSON, strings as they are), the bakery's owner and
  # plan, and whatever files the block adds.
  def instance(lines = [], goals: GOALS, brain_toml: BRAIN_TOML, watch_toml: nil, name: SecureRandom.hex(4))
    root = Pathname(@instances).join(name)
    root.join("vault/PROCESSED/_ledger").mkpath
    root.join("vault/PLANNING").mkpath
    root.join("config").mkpath
    root.join("vault/PROCESSED/_ledger/events.jsonl").binwrite(lines.map { it.is_a?(String) ? it : it.to_json }.join("\n") + "\n")
    root.join("vault/PLANNING/goals.md").write(goals)
    root.join("config/brain.toml").write(brain_toml)
    root.join("config/watch.toml").write(watch_toml) if watch_toml
    yield root if block_given?
    root
  end

  def event(seq, type, id: nil, data: {}, by: "owner", date: "2026-11-20", source: "chat", **extra)
    { "seq" => seq, "ts" => "2026-11-20T09:00:00-03:00", "type" => type, "id" => id, "date" => date, "by" => by,
      "prov" => (by == "agent" ? "observado" : "declarado"), "source" => source, "data" => data, **extra.transform_keys(&:to_s) }.compact
  end

  def owner_added(seq = 1)
    event(seq, "person.added", id: "voce", data: { "name" => "Você (demo)", "role" => "sócio-padeiro" })
  end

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

  GOALS = <<~MARKDOWN
    # PLANNING

    ## GOAL-1 — Abrir o segundo ponto da Forno & Farinha
    - status: ativo
    - horizonte: 2027-02-15

    ### PROJ-1 — Reforma do novo ponto
    - status: ativo
    - dono: voce
    - [ ] PROJ-1.1 Projeto executivo aprovado · prazo: 2026-12-10 · peso: 2
  MARKDOWN

  BRAIN_TOML = <<~TOML
    [owner]
    id = "voce"
    name = "Você (demo)"
  TOML
end

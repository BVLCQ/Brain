require "open3"

# A Brain in a process of its own, with a database and an originals' folder of its own (`CHILD_FILES`), for what cannot be
# done inside a test's transaction: a kill, a full disk, two processes at once.
module ChildBrain
  def child_brain
    @child_brain ||= Pathname(File.realpath(Dir.mktmpdir("brain-child-", "/tmp"))).tap do |folder|
      source = SQLite3::Database.new(File.expand_path(ApplicationRecord.connection_db_config.database, Rails.root), readonly: true)
      source.execute("VACUUM INTO ?", [ folder.join("brain.sqlite3").to_s ])
      source.close
    end
  end

  def after_teardown
    super
  ensure
    FileUtils.rm_rf(@child_brain) if @child_brain
  end

  # Runs `script` there, and answers what it printed and how it ended.
  def run_child(script, env = {})
    env = { "RAILS_ENV" => "test", "DATABASE_URL" => "sqlite3:#{child_brain.join("brain.sqlite3")}", "CHILD_FILES" => child_brain.join("files").to_s }.merge(env)
    Open3.capture2e(env, "bin/rails", "runner", "ActiveStorage::Blob.service.root = ENV.fetch('CHILD_FILES')\n#{script}", chdir: Rails.root.to_s)
  end

  # The JSON of the line it printed after RESULT.
  def child_result(script, env = {})
    out, = run_child(script, env)
    JSON.parse(out[/RESULT(.*)/, 1] || flunk(out.last(3_000)))
  end
end

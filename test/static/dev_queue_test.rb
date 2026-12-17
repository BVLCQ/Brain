# frozen_string_literal: true

require "test_helper"

# Issue #280: bin/dev runs Solid Queue inside Puma, so development needs a queue database of its own, made by
# db:prepare from db/queue_schema.rb, the way production has one. Without it Puma's plugin dies at boot.
class DevQueueTest < ActiveSupport::TestCase
  test "gives development a queue database in its storage folder, migrated like production's" do
    development = queue_config("development")
    production = queue_config("production")

    assert development, "config/database.yml has no queue database for development"
    assert_equal "storage/development_queue.sqlite3", development.database
    assert_equal production.migrations_paths, development.migrations_paths
  end

  test "keeps a queue schema that creates the table Puma's plugin registers in" do
    schema = Rails.root.join("db/queue_schema.rb")

    assert schema.exist?, "db/queue_schema.rb is missing, so db:prepare cannot create the queue database"
    assert_match(/create_table "solid_queue_processes"/, schema.read)
    assert_match(/create_table "solid_queue_recurring_tasks"/, schema.read)
  end

  test "starts Solid Queue in bin/dev's Puma and points development's jobs at the queue database" do
    assert_match(/^web: SOLID_QUEUE_IN_PUMA=1 /, Rails.root.join("Procfile.dev").read)

    development = Rails.root.join("config/environments/development.rb").read
    assert_match(/^\s*config\.active_job\.queue_adapter = :solid_queue$/, development)
    assert_match(/^\s*config\.solid_queue\.connects_to = \{ database: \{ writing: :queue \} \}$/, development)
  end

  test "leaves the test environment without a queue database, so parallel workers share none" do
    assert_nil queue_config("test")
  end

  private
    def queue_config(env)
      ActiveRecord::Base.configurations.configs_for(env_name: env, name: "queue")
    end
end

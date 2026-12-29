# frozen_string_literal: true

require "test_helper"

class AppConfigTest < ActiveSupport::TestCase
  test "loads Brain::Constants via Zeitwerk" do
    assert_equal 8790, Brain::Constants::INSTALLED_PORT
    assert_equal "brain3", Brain::Constants::MCP_SERVER_NAME
    assert_equal "brain", Brain::Constants::SWITCHED_MCP_SERVER_NAME
  end

  # ADR-0030 item 62: an update that a kill cut leaves the old folder set aside, and a package is read where it is. Item 74: a removal that was cut left a
  # folder nobody has a button for. The reload's block
  # has no start to mend.
  test "puts back at a start what an update left half done, and ends a removal, before it reads any package" do
    start = Rails.root.join("config/initializers/extensions.rb").read[/^Rails\.application\.config\.after_initialize do\n.*?^end$/m]
    assert_equal %w[ Extension::Shelf.mend Extension::Shelf.finish_leaving Brain::Extensions::Declarative.register ], start.scan(/^  (Extension::Shelf\.(?:mend|finish_leaving)|Brain::Extensions::Declarative\.register)\b/).flatten
  end

  # ADR-0006 §2: originals sit on the Disk service at <data dir>/files, beside the databases (ADR-0008 §4).
  test "roots the local Disk service at the data directory's files folder" do
    data_dir = ENV.delete("BRAIN_DATA_DIR")
    assert_equal Rails.root.join("storage/files").to_s, local_storage_root

    ENV["BRAIN_DATA_DIR"] = "/srv/brain-data"
    assert_equal "/srv/brain-data/files", local_storage_root
  ensure
    data_dir ? ENV["BRAIN_DATA_DIR"] = data_dir : ENV.delete("BRAIN_DATA_DIR")
  end

  # spec/01 §3 (issue #218): the four SQLite files live in the data directory's storage/ folder; without one, in the app's.
  test "keeps production's databases in the data directory's storage folder, the ones StorageLocation moves" do
    data_dir = ENV.delete("BRAIN_DATA_DIR")
    assert_equal %w[ storage ], production_databases.map { File.dirname(it) }.uniq

    ENV["BRAIN_DATA_DIR"] = "/srv/brain-data"
    assert_equal %w[ /srv/brain-data/storage ], production_databases.map { File.dirname(it) }.uniq
    assert_equal Brain::StorageLocation::DATABASES, production_databases.map { File.basename(it, ".sqlite3") }
  ensure
    data_dir ? ENV["BRAIN_DATA_DIR"] = data_dir : ENV.delete("BRAIN_DATA_DIR")
  end

  test "defaults I18n locale to pt-BR" do
    assert_equal :"pt-BR", I18n.default_locale
    assert_equal "Brain", I18n.t("app_name")
  end

  private
    def production_databases
      ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/database.yml")).fetch("production").values.map { it.fetch("database") }
    end

    def local_storage_root
      ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/storage.yml")).dig("local", "root").to_s
    end
end

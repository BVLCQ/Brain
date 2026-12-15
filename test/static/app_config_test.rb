# frozen_string_literal: true

require "test_helper"

class AppConfigTest < ActiveSupport::TestCase
  test "loads Brain::Constants via Zeitwerk" do
    assert_equal 8790, Brain::Constants::INSTALLED_PORT
    assert_equal "brain3", Brain::Constants::MCP_SERVER_NAME
    assert_equal "brain", Brain::Constants::SWITCHED_MCP_SERVER_NAME
  end

  # ADR-0006 §2: originals sit on the Disk service at <data dir>/files, the databases' folder (ADR-0008 §4).
  test "roots the local Disk service at the data directory's files folder" do
    data_dir = ENV.delete("BRAIN_DATA_DIR")
    assert_equal Rails.root.join("storage/files").to_s, local_storage_root

    ENV["BRAIN_DATA_DIR"] = "/srv/brain-data"
    assert_equal "/srv/brain-data/files", local_storage_root
  ensure
    data_dir ? ENV["BRAIN_DATA_DIR"] = data_dir : ENV.delete("BRAIN_DATA_DIR")
  end

  test "defaults I18n locale to pt-BR" do
    assert_equal :"pt-BR", I18n.default_locale
    assert_equal "Brain", I18n.t("app_name")
  end

  private
    def local_storage_root
      ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/storage.yml")).dig("local", "root").to_s
    end
end

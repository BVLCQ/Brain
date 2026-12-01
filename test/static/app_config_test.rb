# frozen_string_literal: true

require "test_helper"

class AppConfigTest < ActiveSupport::TestCase
  test "loads Brain::Constants via Zeitwerk" do
    assert_equal 8790, Brain::Constants::INSTALLED_PORT
    assert_equal "brain3", Brain::Constants::MCP_SERVER_NAME
    assert_equal "brain", Brain::Constants::SWITCHED_MCP_SERVER_NAME
  end

  test "defaults I18n locale to pt-BR" do
    assert_equal :"pt-BR", I18n.default_locale
    assert_equal "Brain", I18n.t("app_name")
  end
end

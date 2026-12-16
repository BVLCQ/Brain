require "test_helper"

# Configurações › Instância (B-10, N-10): the system named the same way on every machine Brain runs on.
class Configurations::InstanceTest < ActiveSupport::TestCase
  test "names the system it runs on, Windows through WSL2" do
    assert_equal "macos", instance(host_os: "darwin25").system
    assert_equal "linux", instance(host_os: "linux-gnu").system
    assert_equal "wsl", instance(host_os: "linux-gnu", env: { "WSL_DISTRO_NAME" => "Ubuntu" }).system
    assert_equal "other", instance(host_os: "mingw32").system
  end

  test "shows the version, the MCP server's name and the address" do
    subject = instance(host_os: "darwin25")

    assert_equal Brain::Constants::VERSION, subject.version
    assert_equal Brain::Constants::MCP_SERVER_NAME, subject.mcp_server
    assert_equal "http://127.0.0.1:3000", subject.address
  end

  private
    def instance(host_os:, env: {})
      Configurations::Instance.new(address: "http://127.0.0.1:3000", host_os:, env:)
    end
end

# This installation as Configurações › Instância shows it (B-09, B-10, N-10): the version, the system it runs on, the
# MCP server's name and the address it answers on. Never the data folder's path or a command (L-07).
class Configurations::Instance
  attr_reader :address

  def initialize(address:, host_os: RbConfig::CONFIG["host_os"], env: ENV)
    @address, @host_os, @env = address, host_os.to_s, env
  end

  def version
    Brain::Constants::VERSION
  end

  # Windows runs Brain inside WSL2 (N-10), which says so in its environment.
  def system
    if @host_os.include?("darwin")
      "macos"
    elsif @host_os.include?("linux")
      @env["WSL_DISTRO_NAME"].present? ? "wsl" : "linux"
    else
      "other"
    end
  end

  def mcp_server
    Brain::Constants::MCP_SERVER_NAME
  end
end

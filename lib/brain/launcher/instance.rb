# frozen_string_literal: true

require "pathname"
require "rbconfig"
require_relative "../constants"

module Brain
  module Launcher
    # The installed Brain on this machine, read the way script/install leaves it (spec/08 §2, ADR-0008 P8-02 Amendment):
    # the data folder, the app folder with `current`, the port recorded in `<data>/port`, and the login service. The icon
    # and the CLI find the Brain through it, on whatever port the installer picked (B-10).
    #
    # Plain Ruby, no Rails: `bin/brain` loads it before anything else, and the icon runs `bin/brain open`.
    class Instance
      LABEL = "app.brain3.default"

      # B-10: until the switch, the app, the icon and the command are Brain 3's, so they never take Brain 2's names.
      NAME = "Brain 3"
      COMMAND = "brain3"

      attr_reader :env, :home

      def initialize(env: ENV, home: Dir.home, host_os: RbConfig::CONFIG["host_os"], kernel_release: nil)
        @env = env
        @home = Pathname(home)
        @host_os = host_os
        @kernel_release = kernel_release
      end

      # :macos, :wsl or :linux. WSL2 is Linux with the Windows browser and desktop beside it (B-05).
      def os
        @os ||= if @host_os.include?("darwin")
          :macos
        elsif env["WSL_DISTRO_NAME"].to_s != "" || kernel_release.match?(/microsoft|wsl/i)
          :wsl
        else
          :linux
        end
      end

      def macos? = os == :macos
      def wsl? = os == :wsl

      def data_dir
        Pathname(present(env["BRAIN_DATA_DIR"]) || (macos? ? home.join("Library/Application Support/Brain") : xdg_data.join("brain")))
      end

      def app_dir
        Pathname(present(env["BRAIN_APP_DIR"]) || (macos? ? home.join(".local/share/brain-app") : xdg_data.join("brain-app")))
      end

      def current_dir = app_dir.join("current")

      # The port the installer recorded; the installed default when there is none, or it is not a port.
      def port
        recorded = data_dir.join("port").read.strip
        recorded.match?(/\A[1-9]\d{0,4}\z/) && recorded.to_i <= 65_535 ? recorded.to_i : Constants::INSTALLED_PORT
      rescue SystemCallError
        Constants::INSTALLED_PORT
      end

      def base_url = "http://127.0.0.1:#{port}"

      def launch_code_path = data_dir.join("launch-code")

      # The service's environment, NAME=value per line, written by the installer for a start without a service manager.
      def service_env_path = data_dir.join("service.env")

      def launchd_plist = home.join("Library/LaunchAgents/#{LABEL}.plist")
      def systemd_unit = Pathname(present(env["XDG_CONFIG_HOME"]) || home.join(".config")).join("systemd/user/#{LABEL}.service")

      def log_file = data_dir.join("log/brain.log")

      # What the icon runs: the wrapper the installer writes, which starts bin/brain with the service's Ruby.
      def command_path = home.join(".local/bin", COMMAND)

      private
        def xdg_data = Pathname(present(env["XDG_DATA_HOME"]) || home.join(".local/share"))

        def kernel_release
          @kernel_release ||= File.exist?("/proc/sys/kernel/osrelease") ? File.read("/proc/sys/kernel/osrelease") : ""
        end

        def present(value)
          value.to_s.empty? ? nil : value.to_s
        end
    end
  end
end

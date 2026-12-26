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
      COMMAND_MARK = "# brain3-command:"

      # What script/install leaves in the app folder when it takes the service or the command from another data folder's Brain, or
      # from one it cannot tell.
      SHARED = "shared"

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
        Pathname(present(env["BRAIN_DATA_DIR"]) || standard_data_dir)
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

      # The owner's choice on "Iniciar o Brain com o sistema" (LoginStart): :off, :on (anything else, no file included), or
      # nil when the file is there and cannot be read. script/install reads the same file.
      def login_choice
        login_start_path.binread.strip == "off" ? :off : :on
      rescue Errno::ENOENT
        :on
      rescue SystemCallError
        nil
      end

      def login_start_path = data_dir.join("login-start")

      # Whose the registered login service is. Every Brain of a machine has the same service name, so only its file tells, by
      # the data folder it names: :ours, :other, :none (no file), or :unreadable, one that cannot be read or names none.
      def login_service
        folder = named_folder((macos? ? launchd_plist : systemd_unit).binread) or return :unreadable
        same_folder?(folder, data_dir.to_s) ? :ours : :other
      rescue Errno::ENOENT
        :none
      rescue SystemCallError
        :unreadable
      end

      # Whose a command of ~/.local/bin is, by the data folder its wrapper names, as login_service says: the last Brain
      # installed has the command, and the icon, which runs it. A file without Brain 3's mark is nobody's here (:none).
      def command_owner(path = command_path)
        return :none if path.symlink?

        text = path.binread.force_encoding(Encoding::UTF_8).scrub
        return :none unless text.lines.first(2).any? { it.start_with?(COMMAND_MARK) }

        folder = text[/^BRAIN_DATA_DIR='(.+)'$/, 1] or return :unreadable
        same_folder?(folder.gsub("'\\''", "'"), data_dir.to_s) ? :ours : :other
      rescue Errno::ENOENT
        :none
      rescue SystemCallError
        :unreadable
      end

      # Whether another Brain is known to run from this app folder: script/install said so when it took the command from one,
      # or the standard data folder is not this one and holds an installed Brain.
      def app_shared?
        app_dir.join(SHARED).exist? || (!same_folder?(standard_data_dir.to_s, data_dir.to_s) && standard_data_dir.join("service.env").exist?)
      end

      def launchd_plist = home.join("Library/LaunchAgents/#{LABEL}.plist")
      def systemd_unit = Pathname(present(env["XDG_CONFIG_HOME"]) || home.join(".config")).join("systemd/user/#{LABEL}.service")

      def log_file = data_dir.join("log/brain.log")

      # What the icon runs: the wrapper the installer writes, which starts bin/brain with the service's Ruby.
      def command_path = home.join(".local/bin", COMMAND)

      private
        # As script/install writes it: xml_escape in the plist, systemd_quote in the unit.
        def named_folder(file)
          text = file.force_encoding(Encoding::UTF_8).scrub
          if macos?
            text[%r{<key>BRAIN_DATA_DIR</key>\s*<string>([^<]+)</string>}, 1]&.gsub(/&(lt|gt|quot|amp);/) { { "lt" => "<", "gt" => ">", "quot" => '"', "amp" => "&" }[$1] }
          else
            text[/^Environment="BRAIN_DATA_DIR=(.+)"$/, 1]&.gsub(/\\(.)|%%/) { $1 || "%" }
          end
        end

        def same_folder?(one, other)
          File.expand_path(one) == File.expand_path(other) || File.identical?(one, other)
        end

        def standard_data_dir = macos? ? home.join("Library/Application Support/Brain") : xdg_data.join("brain")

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

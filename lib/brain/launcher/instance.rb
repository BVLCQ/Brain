# frozen_string_literal: true

require "etc"
require "pathname"
require "rbconfig"
require_relative "../constants"
require_relative "../app_name"

module Brain
  module Launcher
    # The installed Brain on this machine, read the way script/install leaves it (spec/08 §2, ADR-0008 P8-02 Amendment):
    # the data folder, the app folder with `current`, the port recorded in `<data>/port`, and the login service. The icon
    # and the CLI find the Brain through it, on whatever port the installer picked (B-10).
    #
    # Plain Ruby, no Rails: `bin/brain` loads it before anything else, and the icon runs `bin/brain open`.
    class Instance
      # The login service of the standard data folder, and of every folder before #383 (`label`).
      LABEL = "app.brain3.default"
      NAMED = /\Aapp\.brain3\.[a-z0-9]+\z/
      RECORDED_LABEL = /^BRAIN_SERVICE=(app\.brain3\.[a-z0-9]+)$/

      # The command every installed Brain has, before the switch and after it (B-10): the icon and the agents' configs call it by its address. `SHORT` is
      # the one a person types, held by Brain 2 or by another program on many computers, and then left.
      COMMAND = "brain3"
      SHORT = "brain"
      COMMAND_MARK = "# brain3-command:"

      # What script/install leaves in the app folder when another data folder's Brain has a service or the command, or when it
      # cannot tell whose one of them is.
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

      # What the app is called now: "Brain 3", or "Brain" after the switch from Brain 2 (Brain::AppName).
      def name = AppName.at(data_dir)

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

      # The name of this data folder's login service (#383): the one script/install recorded, or the default, which is recorded
      # nowhere. Only the installer gives a new name, so a Brain that was only updated keeps the default one, and an install cut
      # before the new file was there leaves the old one in use: the name whose file is this folder's comes first.
      def label
        names = [ recorded_label, LABEL ].compact
        names.find { service_of(it) == :ours } || held_labels.first || names.first
      end

      # Every name whose file is this folder's: more than one after an installer from before the names, saved and run again,
      # wrote the default file beside this folder's own.
      def held_labels
        file = service_file(LABEL)
        file.dirname.glob("app.brain3.*#{file.extname}").map { it.basename(file.extname).to_s }.sort
          .select { NAMED.match?(it) && service_of(it) == :ours }
      end

      # Whose the registered login service is, by the data folder its file names: :ours, :other, :none (no file), or
      # :unreadable, one that cannot be read or names none.
      def login_service = service_of(label)

      # Whether the text of a service's file names this data folder, as login_service reads it.
      def names_data_dir?(text) = named_folder(text.dup)&.then { same_data_dir?(it) } || false

      def same_data_dir?(folder) = same_folder?(folder.to_s, data_dir.to_s)

      # Whether this folder still goes by the name every folder had, with none of its own: then only the file tells whose the
      # service is.
      def shared_label? = label == LABEL && !same_folder?(standard_data_dir.to_s, data_dir.to_s)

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

      # Whether another Brain is known to run from this app folder: script/install said so when it met one's service or command,
      # or the standard data folder is not this one and holds an installed Brain.
      def app_shared?
        app_dir.join(SHARED).exist? || (!same_folder?(standard_data_dir.to_s, data_dir.to_s) && standard_data_dir.join("service.env").exist?)
      end

      # The app folder as the service's file spells it: whoever asks may know it by its real address, and the installer wrote the one
      # it was given (/home is a link on some systems).
      def spelled_app_dir
        spelled = working_folder(service_file.binread)&.delete_suffix("/current")
        spelled && same_folder?(spelled, app_dir.to_s) ? spelled : app_dir.to_s
      rescue SystemCallError
        app_dir.to_s
      end

      def service_file(name = label) = macos? ? launchd_plist(name) : systemd_unit(name)
      def launchd_plist(name = label) = home.join("Library/LaunchAgents/#{name}.plist")
      def systemd_unit(name = label) = config_home.join("systemd/user/#{name}.service")
      def config_home = Pathname(present(env["XDG_CONFIG_HOME"]) || home.join(".config"))

      # The folders of apps of a Mac, his own first: he may drag an icon to the system's. Of any home but his, a stand-in inside it.
      def app_folders = distinct(home.join("Applications"), system_apps)
      def system_apps = own_home? ? Pathname("/Applications") : home.join("System/Applications")

      # His desktop on Linux, whose folder has a name in his own language (the XDG user directories), and the one it has where nothing says.
      def desktop_folders
        named = config_home.join("user-dirs.dirs").then { it.file? ? it.binread.force_encoding(Encoding::UTF_8).scrub : "" }[/^\s*XDG_DESKTOP_DIR="(.+)"/, 1]
        distinct(*(Pathname(named.sub(/\A\$HOME(?=\/|\z)/) { home.to_s }) if named), home.join("Desktop"))
      rescue SystemCallError
        [ home.join("Desktop") ]
      end

      # Where script/install writes its logs, outside the data and the app: they outlive both.
      def logs_dir = macos? ? home.join("Library/Logs/Brain") : Pathname(present(env["XDG_STATE_HOME"]) || home.join(".local/state")).join("brain")

      def log_file = data_dir.join("log/brain.log")

      # What the icon runs: the wrapper the installer writes, which starts bin/brain with the service's Ruby.
      def command_path = home.join(".local/bin", COMMAND)
      def short_command_path = home.join(".local/bin", SHORT)

      # The one to tell a person to type.
      def typed_command = name == AppName::SWITCHED && command_owner(short_command_path) == :ours ? SHORT : COMMAND

      private
        # Two names of one folder, one a link to the other, are one.
        def distinct(*folders) = folders.uniq { it.exist? ? it.realpath : it }

        # The home of who runs this, as the system has it: a test's or a drill's is another, whatever HOME says.
        def own_home?
          account = Etc.getpwuid
          !account.nil? && same_folder?(account.dir, home.to_s)
        rescue ArgumentError
          false
        end

        def recorded_label
          service_env_path.binread[RECORDED_LABEL, 1]
        rescue SystemCallError
          nil
        end

        def service_of(name)
          folder = named_folder(service_file(name).binread) or return :unreadable
          same_folder?(folder, data_dir.to_s) ? :ours : :other
        rescue Errno::ENOENT
          :none
        rescue SystemCallError
          :unreadable
        end

        # As ServiceFiles writes it, or as another program saved it again:
        # tabs, a value with no quotes. Its service_folder reads the same.
        def named_folder(file)
          text = file.force_encoding(Encoding::UTF_8).scrub
          if macos?
            unescape(text[%r{<key>BRAIN_DATA_DIR</key>\s*<string>([^<]+)</string>}, 1])
          else
            value = text[/^\s*Environment\s*=\s*"BRAIN_DATA_DIR=(.+)"\s*$/, 1] || text[/^\s*Environment\s*=\s*BRAIN_DATA_DIR=([^\s"']+)\s*$/, 1]
            value&.gsub(/\\(.)|%%/) { $1 || "%" }
          end
        end

        def working_folder(file)
          text = file.force_encoding(Encoding::UTF_8).scrub
          macos? ? unescape(text[%r{<key>WorkingDirectory</key>\s*<string>([^<]+)</string>}, 1]) : text[/^WorkingDirectory=(.+)$/, 1]&.gsub("%%", "%")
        end

        def unescape(xml) = xml&.gsub(/&(lt|gt|quot|amp);/) { { "lt" => "<", "gt" => ">", "quot" => '"', "amp" => "&" }[$1] }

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

# frozen_string_literal: true

require "fileutils"
require "pathname"
require_relative "desktop_tools"

module Brain
  module Launcher
    # The app icon (spec/08 §3; B-03, B-05), which runs `brain3 open`:
    #
    # - macOS: `~/Applications/Brain 3.app`, with Brain 2's icon;
    # - Linux: a `brain3.desktop` entry in the applications menu, the same file whatever name is written in it, so what he pinned stays;
    # - Windows through WSL2: a "Brain 3" shortcut on the Windows desktop that runs `brain3 open` in this distribution,
    #   whose browser opens through wslview.
    #
    # Named Brain 3 until the switch from Brain 2 and Brain after it (Instance#name, P9-03c), so it never takes the place of Brain 2's own `Brain.app`. Each
    # carries a mark of its own, and an icon of the same name without the mark is left alone and reported, as Brain 2's launcher did: the icon then
    # goes by "Brain 3", so there is always one that opens this Brain. There is one at a time: the other name's goes once this one is in place.
    class Icon
      include DesktopTools

      Error = DesktopTools::Error

      BUNDLE_ID = "app.brain3.launcher"
      DESKTOP_MARK = "X-Brain3-Launcher=true"
      # Where the shortcut's picture is, whatever the shortcut is called.
      WINDOWS_FOLDER = "Brain 3"
      ICONS = Pathname(__dir__).join("icons")

      # Brain 2's icon, 512 px, as the release serves it (favicon, apple-touch-icon and the manifest's icon).
      ICON_PNG = Pathname(__dir__).join("../../../public/icon.png").expand_path

      # The .icns types that hold a PNG, by size (Brain 2's `build_icns`): 512 px covers the Dock on a Retina screen.
      ICNS_PNG_TYPE = { 512 => "ic09" }.freeze

      # `occupied` is the place of the name of now, when it has somebody else's icon.
      Outcome = Data.define(:path, :installed, :occupied) do
        def installed? = installed
      end

      # What a shortcut of a name says of itself, which is how it is known to be Brain's.
      def self.description(name) = "Abre o #{name}"

      def initialize(instance, runner:)
        @instance = instance
        @runner = runner
      end

      def install
        occupied = nil
        [ @instance.name, AppName::FIRST ].uniq.each do |name|
          path, taken = write(name)
          if taken
            remove(AppName::NAMES - [ name ]) unless one_file?
            return Outcome.new(path:, installed: true, occupied:)
          end
          occupied ||= path
        end
        Outcome.new(path: occupied, installed: false, occupied:)
      end

      # The names this Brain's own icon is there by: none when he took it away, and two after a cut or an older version's install.
      def there
        case @instance.os
        when :macos then AppName::NAMES.select { ours_on_macos?(app_bundle(it)) }
        when :wsl then shortcuts
        else ours_on_linux? ? [ desktop_entry.read[/^Name=(.*)$/, 1].to_s ] : []
        end
      end

      # The name of now, for an icon that is there: one he took away is not made again (B-19).
      def follow = (install unless settled?)
      def settled? = there.then { it.empty? || it == [ @instance.name ] }

      # Takes away what is this Brain's own by those names, and answers whether anything went.
      def remove(names = AppName::NAMES)
        case @instance.os
        when :macos then names.map { app_bundle(it) }.select { ours_on_macos?(it) }.each { FileUtils.rm_rf(it) }.any?
        when :wsl then names.map { remove_shortcut(it) }.any?
        else ours_on_linux? && desktop_entry.delete.positive?
        end
      end

      def app_bundle(name = @instance.name) = @instance.home.join("Applications", "#{name}.app")

      # An .icns that holds the 512 px PNG as it is, built by hand as Brain 2's launcher did when sips and iconutil were
      # missing, so the install needs neither and the release carries no opaque icon file.
      def self.icns(png, size: 512)
        entry = ICNS_PNG_TYPE.fetch(size) + [ 8 + png.bytesize ].pack("N") + png
        "icns".b + [ 8 + entry.bytesize ].pack("N") + entry
      end

      def desktop_entry
        data = @instance.env["XDG_DATA_HOME"].to_s
        Pathname(data.empty? ? @instance.home.join(".local/share") : data).join("applications/#{Instance::COMMAND}.desktop")
      end

      private
        # The icon of a name, in its place, and whether it was written: never over one that is not this Brain's.
        def write(name)
          case @instance.os
          when :macos then write_app_bundle(name)
          when :wsl then write_windows_shortcut(name)
          else install_desktop_entry(name)
          end
        end

        def one_file? = !@instance.macos? && !@instance.wsl?

        # --- macOS -----------------------------------------------------------------------------------------------------

        def write_app_bundle(name)
          target = app_bundle(name)
          free = ours_on_macos?(target) || !(target.exist? || target.symlink?)
          write_bundle(target, plist: info_plist(name), executable: Instance::COMMAND, script: mac_launcher(name), icns: self.class.icns(ICON_PNG.binread)) if free
          [ target, free ]
        end

        def ours_on_macos?(target)
          return false unless target.exist? && !target.symlink?

          result = @runner.run("plutil", "-extract", "CFBundleIdentifier", "raw", "-o", "-", target.join("Contents/Info.plist"), timeout: 3)
          result.ok? && result.out.strip == BUNDLE_ID
        end

        def info_plist(name)
          bundle_plist({ "CFBundleName" => name, "CFBundleDisplayName" => name, "CFBundleIdentifier" => BUNDLE_ID, "CFBundleExecutable" => Instance::COMMAND, "LSApplicationCategoryType" => "public.app-category.productivity" })
        end

        # What the click runs. A failure says so in a dialog, with the log, as Brain 2's icon did, and with the last line
        # `open` wrote on stderr: why, in plain words (an update it could not settle names the folders). That line reaches
        # osascript as an argument, never inside the script.
        def mac_launcher(name)
          <<~SH
            #!/bin/sh
            # #{name}'s icon (spec/08 §3): runs `#{Instance::COMMAND} open`. script/install writes it again on every run.
            LOG=#{sh(@instance.data_dir.join("log/launcher.log"))}
            WHY_FILE=$(mktemp "${TMPDIR:-/tmp}/brain3-open.XXXXXX") || WHY_FILE=/dev/null
            #{sh(@instance.command_path)} open >>"$LOG" 2>"$WHY_FILE"
            STATUS=$?
            cat "$WHY_FILE" >>"$LOG" 2>/dev/null
            WHY=$(tail -n 1 "$WHY_FILE" 2>/dev/null)
            [ "$WHY_FILE" = /dev/null ] || rm -f "$WHY_FILE"
            [ "$STATUS" -eq 0 ] && exit 0
            osascript - "$LOG" "$WHY" >/dev/null 2>&1 <<'OSA'
            on run argv
              set why to item 2 of argv
              if why is not "" then set why to return & return & why
              display dialog "Não consegui abrir o #{name}." & why & return & return & "Detalhes em:" & return & (item 1 of argv) buttons {"OK"} default button "OK" with icon caution
            end run
            OSA
            exit 1
          SH
        end

        # --- Linux -----------------------------------------------------------------------------------------------------

        def install_desktop_entry(name)
          free = ours_on_linux? || !desktop_entry.exist?
          write_desktop_entry(desktop_entry, desktop_file(name)) if free
          [ desktop_entry, free ]
        end

        def ours_on_linux? = desktop_entry.file? && desktop_entry.read.include?(DESKTOP_MARK)

        def desktop_file(name)
          <<~DESKTOP
            [Desktop Entry]
            Type=Application
            Version=1.5
            Name=#{name}
            Comment=#{self.class.description(name)}
            Exec=#{desktop_quote(@instance.command_path)} open
            Icon=#{desktop_string(@instance.current_dir.join("public/icon.png"))}
            Terminal=false
            StartupNotify=false
            Categories=Office;
            #{DESKTOP_MARK}
          DESKTOP
        end

        # --- Windows through WSL2 --------------------------------------------------------------------------------------

        # PowerShell makes the shortcut.
        SHORTCUT_SCRIPT = <<~PS1
          $ErrorActionPreference = 'Stop'
          $shell = New-Object -ComObject WScript.Shell
          if (Test-Path -LiteralPath $env:BRAIN3_LNK) {
            if ($shell.CreateShortcut($env:BRAIN3_LNK).Description -ne $env:BRAIN3_MARK) { exit 3 }
          }
          $link = $shell.CreateShortcut($env:BRAIN3_LNK)
          $link.TargetPath = Join-Path $env:SystemRoot 'System32\\wsl.exe'
          $link.Arguments = $env:BRAIN3_ARGS
          $link.IconLocation = $env:BRAIN3_ICON + ',0'
          $link.WindowStyle = 7
          $link.Description = $env:BRAIN3_MARK
          $link.Save()
        PS1

        FOLDERS_SCRIPT = "[Environment]::GetFolderPath('Desktop'); $env:LOCALAPPDATA"

        # Each on a line of its own, since PowerShell reads its stdin a line at a time.
        LIST_SCRIPT = [
          "$shell = New-Object -ComObject WScript.Shell; $desktop = [Environment]::GetFolderPath('Desktop');",
          "foreach ($name in $env:BRAIN3_NAMES.Split('|')) { $path = Join-Path $desktop ($name + '.lnk');",
          "if ((Test-Path -LiteralPath $path) -and ($shell.CreateShortcut($path).Description -eq ('Abre o ' + $name))) { $name } }\n"
        ].join(" ").freeze

        # The shortcut goes only when it is this Brain's (its description is the mark it was given).
        REMOVE_SCRIPT = <<~PS1
          $ErrorActionPreference = 'Stop'
          $desktop = [Environment]::GetFolderPath('Desktop')
          $path = Join-Path $desktop ($env:BRAIN3_NAME + '.lnk')
          if (Test-Path -LiteralPath $path) {
            $shell = New-Object -ComObject WScript.Shell
            if ($shell.CreateShortcut($path).Description -eq $env:BRAIN3_MARK) { Remove-Item -LiteralPath $path }
          }
        PS1

        def shortcuts
          result = powershell(LIST_SCRIPT, env: { "BRAIN3_NAMES" => AppName::NAMES.join("|") })
          raise Error, "não consegui ver a área de trabalho do Windows" unless result.ok?

          result.out.lines.map(&:strip) & AppName::NAMES
        end

        def remove_shortcut(name) = powershell(REMOVE_SCRIPT, env: { "BRAIN3_NAME" => name, "BRAIN3_MARK" => self.class.description(name) }).ok?

        def write_windows_shortcut(name)
          desktop, local = powershell(FOLDERS_SCRIPT).out.lines.map(&:strip)
          raise Error, "não encontrei a área de trabalho do Windows" if desktop.to_s.empty? || local.to_s.empty?

          icon_dir = Pathname(wslpath("-u", local)).join(WINDOWS_FOLDER)
          icon_dir.mkpath
          FileUtils.cp(ICONS.join("brain3.ico"), icon_dir.join("brain3.ico"))
          shortcut = "#{desktop}\\#{name}.lnk"
          values = {
            "BRAIN3_LNK" => shortcut, "BRAIN3_ICON" => "#{local}\\#{WINDOWS_FOLDER}\\brain3.ico", "BRAIN3_MARK" => self.class.description(name),
            "BRAIN3_ARGS" => "-d #{windows_quote(distribution)} -e #{windows_quote(@instance.command_path)} open"
          }

          result = powershell(SHORTCUT_SCRIPT, env: values)
          # The script exits 3 when a shortcut of that name is someone else's, and leaves it as it is.
          raise Error, "o Windows recusou o atalho #{shortcut}" unless result.ok? || result.code == 3

          [ shortcut, result.ok? ]
        end

        def wslpath(*args)
          result = @runner.run("wslpath", *args)
          raise Error, "o wslpath não converteu #{args.last}" unless result.ok?

          result.out.strip
        end
    end
  end
end

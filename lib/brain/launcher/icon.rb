# frozen_string_literal: true

require "fileutils"
require "pathname"
require "securerandom"
require_relative "../constants"

module Brain
  module Launcher
    # The app icon (spec/08 §3; B-03, B-05), which runs `brain3 open`:
    #
    # - macOS: `~/Applications/Brain 3.app`, with Brain 2's icon;
    # - Linux: a `brain3.desktop` entry in the applications menu;
    # - Windows through WSL2: a "Brain 3" shortcut on the Windows desktop that runs `brain3 open` in this distribution,
    #   whose browser opens through wslview.
    #
    # Named Brain 3 until the switch (B-10), so it never takes the place of Brain 2's own `Brain.app`. Each carries a mark
    # of its own, and an icon of the same name without the mark is left alone and reported, as Brain 2's launcher did.
    class Icon
      Error = Class.new(StandardError)

      BUNDLE_ID = "app.brain3.launcher"
      DESKTOP_MARK = "X-Brain3-Launcher=true"
      SHORTCUT_DESCRIPTION = "Abre o #{Instance::NAME}"
      ICONS = Pathname(__dir__).join("icons")

      # Brain 2's icon, 512 px, as the release serves it (favicon, apple-touch-icon and the manifest's icon).
      ICON_PNG = Pathname(__dir__).join("../../../public/icon.png").expand_path

      # The .icns types that hold a PNG, by size (Brain 2's `build_icns`): 512 px covers the Dock on a Retina screen.
      ICNS_PNG_TYPE = { 512 => "ic09" }.freeze

      Outcome = Data.define(:path, :installed) do
        def installed? = installed
      end

      def initialize(instance, runner:)
        @instance = instance
        @runner = runner
      end

      def install
        case @instance.os
        when :macos then install_app_bundle
        when :wsl then install_windows_shortcut
        else install_desktop_entry
        end
      end

      def app_bundle = @instance.home.join("Applications", "#{Instance::NAME}.app")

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
        # --- macOS -----------------------------------------------------------------------------------------------------

        def install_app_bundle
          target = app_bundle
          if target.exist? && !ours_on_macos?(target)
            Outcome.new(path: target, installed: false)
          else
            draft = target.dirname.join(".#{target.basename}.#{SecureRandom.hex(4)}")
            contents = draft.join("Contents")
            contents.join("MacOS").mkpath
            contents.join("Resources").mkpath
            contents.join("Info.plist").write(info_plist)
            contents.join("MacOS", Instance::COMMAND).write(mac_launcher)
            contents.join("MacOS", Instance::COMMAND).chmod(0o755)
            contents.join("Resources/brain3.icns").binwrite(self.class.icns(ICON_PNG.binread))
            FileUtils.rm_rf(target)
            File.rename(draft, target)
            # Finder reads the icon again when the bundle's date changes.
            FileUtils.touch(target)
            Outcome.new(path: target, installed: true)
          end
        ensure
          FileUtils.rm_rf(draft) if draft&.exist?
        end

        def ours_on_macos?(target)
          result = @runner.run("plutil", "-extract", "CFBundleIdentifier", "raw", "-o", "-", target.join("Contents/Info.plist"), timeout: 3)
          result.ok? && result.out.strip == BUNDLE_ID
        end

        def info_plist
          entries = {
            "CFBundleName" => Instance::NAME, "CFBundleDisplayName" => Instance::NAME, "CFBundleIdentifier" => BUNDLE_ID,
            "CFBundleExecutable" => Instance::COMMAND, "CFBundleIconFile" => "brain3", "CFBundlePackageType" => "APPL",
            "CFBundleShortVersionString" => Constants::VERSION, "CFBundleVersion" => Constants::VERSION,
            "LSMinimumSystemVersion" => "14.0", "LSApplicationCategoryType" => "public.app-category.productivity"
          }

          <<~PLIST
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
            #{entries.map { |key, value| "  <key>#{key}</key>\n  <string>#{xml(value)}</string>" }.join("\n")}
              <key>NSHighResolutionCapable</key>
              <true/>
            </dict>
            </plist>
          PLIST
        end

        # What the click runs. A failure says so in a dialog, with the log, as Brain 2's icon did, and with the last line
        # `open` wrote on stderr: why, in plain words (an update it could not settle names the folders). That line reaches
        # osascript as an argument, never inside the script.
        def mac_launcher
          <<~SH
            #!/bin/sh
            # #{Instance::NAME}'s icon (spec/08 §3): runs `#{Instance::COMMAND} open`. script/install writes it again on every run.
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
              display dialog "Não consegui abrir o #{Instance::NAME}." & why & return & return & "Detalhes em:" & return & (item 1 of argv) buttons {"OK"} default button "OK" with icon caution
            end run
            OSA
            exit 1
          SH
        end

        # --- Linux -----------------------------------------------------------------------------------------------------

        def install_desktop_entry
          target = desktop_entry
          if target.exist? && !target.read.include?(DESKTOP_MARK)
            Outcome.new(path: target, installed: false)
          else
            target.dirname.mkpath
            draft = target.sub_ext(".#{SecureRandom.hex(4)}.partial")
            draft.write(desktop_file)
            draft.chmod(0o644)
            File.rename(draft, target)
            Outcome.new(path: target, installed: true)
          end
        end

        def desktop_file
          <<~DESKTOP
            [Desktop Entry]
            Type=Application
            Version=1.5
            Name=#{Instance::NAME}
            Comment=#{SHORTCUT_DESCRIPTION}
            Exec=#{desktop_quote(@instance.command_path)} open
            Icon=#{desktop_string(@instance.current_dir.join("public/icon.png"))}
            Terminal=false
            StartupNotify=false
            Categories=Office;
            #{DESKTOP_MARK}
          DESKTOP
        end

        # --- Windows through WSL2 --------------------------------------------------------------------------------------

        # PowerShell makes the shortcut; every value reaches it through the environment (WSLENV), none inside the script.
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

        def install_windows_shortcut
          desktop, local = powershell(FOLDERS_SCRIPT).out.lines.map(&:strip)
          raise Error, "não encontrei a área de trabalho do Windows" if desktop.to_s.empty? || local.to_s.empty?

          icon_dir = Pathname(wslpath("-u", local)).join(Instance::NAME)
          icon_dir.mkpath
          FileUtils.cp(ICONS.join("brain3.ico"), icon_dir.join("brain3.ico"))
          shortcut = "#{desktop}\\#{Instance::NAME}.lnk"
          values = {
            "BRAIN3_LNK" => shortcut, "BRAIN3_ICON" => "#{local}\\#{Instance::NAME}\\brain3.ico", "BRAIN3_MARK" => SHORTCUT_DESCRIPTION,
            "BRAIN3_ARGS" => "-d #{windows_quote(distribution)} -e #{windows_quote(@instance.command_path)} open"
          }

          result = powershell(SHORTCUT_SCRIPT, env: values)
          # The script exits 3 when a shortcut of that name is someone else's, and leaves it as it is.
          raise Error, "o Windows recusou o atalho #{shortcut}" unless result.ok? || result.code == 3

          Outcome.new(path: shortcut, installed: result.ok?)
        end

        def distribution
          @instance.env["WSL_DISTRO_NAME"].to_s.then { it.empty? ? raise(Error, "não sei o nome desta distribuição do WSL") : it }
        end

        def powershell(script, env: {})
          shared = [ @instance.env["WSLENV"], *env.keys ].compact.reject(&:empty?).join(":")
          @runner.run("powershell.exe", "-NoProfile", "-NonInteractive", "-Command", "-", stdin: script,
            env: env.merge("WSLENV" => shared), timeout: 60)
        end

        def wslpath(*args)
          result = @runner.run("wslpath", *args)
          raise Error, "o wslpath não converteu #{args.last}" unless result.ok?

          result.out.strip
        end

        # --- quoting ---------------------------------------------------------------------------------------------------

        def xml(value) = value.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub('"', "&quot;")

        def sh(value) = "'#{value.to_s.gsub("'") { %q('\\'') }}'"

        # The Desktop Entry spec: a string value escapes the backslash, and a quoted Exec argument escapes ", `, $ and \.
        def desktop_string(value)
          raise Error, "um caminho com quebra de linha não cabe num .desktop" if value.to_s.match?(/[\r\n]/)

          value.to_s.gsub("\\") { "\\\\" }
        end

        def desktop_quote(value)
          quoted = value.to_s.gsub(/[\\"`$]/) { "\\#{it}" }.gsub("%", "%%")
          %("#{desktop_string(quoted)}")
        end

        def windows_quote(value)
          raise Error, "um caminho com aspas não cabe no atalho do Windows" if value.to_s.include?('"')

          value.to_s.match?(/\s/) ? %("#{value}") : value.to_s
        end
    end
  end
end

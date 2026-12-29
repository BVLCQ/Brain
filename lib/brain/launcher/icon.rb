# frozen_string_literal: true

require "fileutils"
require "pathname"
require_relative "desktop_tools"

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
      include DesktopTools

      Error = DesktopTools::Error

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
            write_bundle(target, plist: info_plist, executable: Instance::COMMAND, script: mac_launcher, icns: self.class.icns(ICON_PNG.binread))
            Outcome.new(path: target, installed: true)
          end
        end

        def ours_on_macos?(target)
          result = @runner.run("plutil", "-extract", "CFBundleIdentifier", "raw", "-o", "-", target.join("Contents/Info.plist"), timeout: 3)
          result.ok? && result.out.strip == BUNDLE_ID
        end

        def info_plist
          bundle_plist({ "CFBundleIdentifier" => BUNDLE_ID, "CFBundleExecutable" => Instance::COMMAND, "LSApplicationCategoryType" => "public.app-category.productivity" })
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
            write_desktop_entry(target, desktop_file)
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

        def wslpath(*args)
          result = @runner.run("wslpath", *args)
          raise Error, "o wslpath não converteu #{args.last}" unless result.ok?

          result.out.strip
        end
    end
  end
end

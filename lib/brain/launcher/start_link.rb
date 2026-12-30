# frozen_string_literal: true

require "digest"
require "pathname"
require "rbconfig"
require_relative "instance"
require_relative "icon"
require_relative "desktop_tools"

module Brain
  module Launcher
    # The address the installed window presses to start a stopped Brain (B-19, spec/08 §3): "O Brain está parado" is served
    # from the worker's cache with nothing behind it, and a link the system hands to a program is the one way out of it.
    #
    # The address is this data folder's own (`brain-` and 12 letters made from the folder's place), so two Brains on one computer
    # each have theirs. Letters alone, because xdg-open 1.1.3 (Ubuntu 22.04 and 24.04) takes an address with a digit before
    # the colon for a file's name.
    #
    # Any site may call it, so what runs is a program with nothing to be told: it reads none of what the address carries, and
    # starts this Brain's service (`brain start`), opening nothing and minting no code. Everything is in `<data>/start-link/`:
    #
    # - `address`: what is registered, and for which folder; written last, so the page offers only what is there;
    # - macOS: `Brain 3.app` (or `Brain.app`, the name the browser asks him about), known to Launch Services, with no Dock icon. The icon's own app cannot take the address: it is a
    #   shell script, which macOS starts without a word of the Apple Event that holds the URL, so it could not tell a press here
    #   from a click on the icon, and would open a tab over the window;
    # - Linux and WSL2: `start`, which a hidden .desktop entry or a key in HKCU\Software\Classes runs.
    class StartLink
      include DesktopTools

      DIRECTORY = "start-link"
      ADDRESS = /\Abrain-[a-p]{12}\z/
      BUNDLE_ID = "app.brain3.start"
      # How the key in Windows is known to be Brain's: a mark, so it stays whatever Brain is called.
      MARK = "Liga o Brain 3 quando a janela dele pede"

      # On no PATH; it comes last on ours, so a test's stand-in is found first.
      LSREGISTER = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support"

      # One line each: PowerShell reads its stdin a line at a time, and goes on after one that failed.
      REGISTER_KEY = [
        "try { $ErrorActionPreference = 'Stop'; $key = 'HKCU:\\Software\\Classes\\' + $env:BRAIN3_ADDRESS;",
        "if ((Test-Path -LiteralPath $key) -and (Get-Item -LiteralPath $key).GetValue('Brain3') -ne $env:BRAIN3_MARK) { exit 3 };",
        "$null = New-Item -Path $key -Force;",
        "Set-ItemProperty -LiteralPath $key -Name 'Brain3' -Value $env:BRAIN3_MARK;",
        "Set-ItemProperty -LiteralPath $key -Name '(default)' -Value ('URL:' + $env:BRAIN3_MARK);",
        "Set-ItemProperty -LiteralPath $key -Name 'URL Protocol' -Value '';",
        "$null = New-Item -Path ($key + '\\shell\\open\\command') -Force;",
        "Set-ItemProperty -LiteralPath ($key + '\\shell\\open\\command') -Name '(default)' -Value ((Join-Path $env:SystemRoot 'System32\\wsl.exe') + ' ' + $env:BRAIN3_ARGS);",
        "exit 0 } catch { exit 1 }\n"
      ].join(" ").freeze

      REMOVE_KEY = [
        "try { $ErrorActionPreference = 'Stop'; $key = 'HKCU:\\Software\\Classes\\' + $env:BRAIN3_ADDRESS;",
        "if ((Test-Path -LiteralPath $key) -and (Get-Item -LiteralPath $key).GetValue('Brain3') -eq $env:BRAIN3_MARK) { Remove-Item -LiteralPath $key -Recurse };",
        "exit 0 } catch { exit 1 }\n"
      ].join(" ").freeze

      def initialize(instance, runner:)
        @instance = instance
        @runner = runner
      end

      # The registered address, without the colon; nil when there is none, when the folder is not where it was, or when what the
      # address runs is gone.
      def address
        name, folder = record.binread.force_encoding(Encoding::UTF_8).split("\n", 2)
        name if name.to_s.match?(ADDRESS) && folder == place && program.file?
      rescue SystemCallError
        nil
      end

      # Tells the system about the address, again if it knows it: the installer does on every run, and Brain each time it
      # starts, which is how one updated from a version before this gets it. true when the system took it. When it did not, what was
      # registered before stays.
      def register
        root.mkpath
        root.chmod(0o700)
        taken = case @instance.os
        when :macos then register_app
        when :wsl then register_key
        else register_desktop_entry
        end
        write_record if taken
        taken
      end

      # Takes back what `register` gave the system, and nothing else: the record goes first, and with it the leave to start. What
      # the system or the disk does not let go of stays, and starts nothing: what it would run is gone with the folder.
      def unregister
        name = address || own_name
        FileUtils.rm_f(record)
        case @instance.os
        when :macos then bundles.select(&:exist?).each { lsregister("-u", it) }
        when :wsl then powershell(REMOVE_KEY, env: { "BRAIN3_ADDRESS" => name, "BRAIN3_MARK" => MARK })
        else forget_desktop_entry(name)
        end
      rescue Error, SystemCallError
        nil
      ensure
        FileUtils.rm_rf(root)
      end

      def root = @instance.data_dir.join(DIRECTORY)
      def record = root.join("address")
      def bundle = root.join("#{@instance.name}.app")

      # What the address runs. The one of the name of now is not there yet between the switch, or the way back, and the next `register`.
      def program
        return root.join("start") unless @instance.macos?

        [ bundle, *bundles ].map { it.join("Contents/MacOS/start") }.then { |programs| programs.find(&:file?) || programs.first }
      end

      def desktop_entry(name = own_name) = Icon.new(@instance, runner: @runner).desktop_entry.dirname.join("#{name}.desktop")

      private
        # Windows is one for all its distributions, whose folders have the same names.
        def own_name
          @own_name ||= begin
            seed = [ (distribution if @instance.wsl?), place ].compact.join("\0")
            "brain-#{Digest::SHA256.hexdigest(seed)[0, 12].tr("0-9a-f", "a-p")}"
          end
        end

        def place = (@instance.data_dir.exist? ? @instance.data_dir.realpath : @instance.data_dir.expand_path).to_s.dup.force_encoding(Encoding::UTF_8)

        def write_record
          draft = root.join("address.partial")
          draft.write("#{own_name}\n#{place}")
          draft.chmod(0o600)
          File.rename(draft, record)
        end

        # It passes on none of its arguments, whatever the system adds: Windows and Linux may put the address itself there.
        def script
          <<~SH
            #!/bin/sh
            # Brain 3's window asks for Brain (spec/08 §3): starts this Brain and nothing else, whatever it is called with.
            BRAIN_DATA_DIR=#{sh(@instance.data_dir.expand_path)}
            BRAIN_APP_DIR=#{sh(@instance.app_dir.expand_path)}
            export BRAIN_DATA_DIR BRAIN_APP_DIR
            unset RUBYOPT RUBYLIB BUNDLE_GEMFILE BUNDLE_PATH BUNDLE_APP_CONFIG GEM_HOME GEM_PATH BRAIN_DEMO
            LANG=#{@instance.macos? ? "en_US.UTF-8" : "C.UTF-8"}
            export LANG
            exec #{sh(RbConfig.ruby)} #{sh(@instance.app_dir.expand_path.join("current/bin/brain"))} start </dev/null >>#{sh(@instance.data_dir.expand_path.join("log/launcher.log"))} 2>&1
          SH
        end

        def register_app
          types = <<~PLIST.gsub(/^/, "  ")
            <key>LSUIElement</key>
            <true/>
            <key>CFBundleURLTypes</key>
            <array>
              <dict>
                <key>CFBundleURLName</key>
                <string>#{BUNDLE_ID}</string>
                <key>CFBundleURLSchemes</key>
                <array>
                  <string>#{own_name}</string>
                </array>
              </dict>
            </array>
          PLIST
          plist = bundle_plist({ "CFBundleIdentifier" => "#{BUNDLE_ID}.#{own_name.delete_prefix("brain-")}", "CFBundleExecutable" => "start" }, extra: types)
          bundles.each { sweep_bundle(it) }
          write_bundle(bundle, plist:, executable: "start", script:, icns: Icon.icns(Icon::ICON_PNG.binread))
          taken = lsregister("-f", bundle).ok?
          # One name at a time, and the one that the system knows stays when it refused the other.
          (bundles - [ bundle ]).select(&:exist?).then { |others| taken ? others.each { forget(it) } : (FileUtils.rm_rf(bundle) if others.any?) }
          taken
        end

        def bundles = AppName::NAMES.map { root.join("#{it}.app") }

        def forget(app)
          lsregister("-u", app)
          FileUtils.rm_rf(app)
        end

        def lsregister(verb, app) = @runner.run("lsregister", verb, app, env: { "PATH" => path_with(LSREGISTER) }, timeout: 30)

        def register_desktop_entry
          write_program
          entry = desktop_entry
          return false if entry.exist? && !entry.read.include?(Icon::DESKTOP_MARK)

          write_desktop_entry(entry, desktop_file)
          kind = "x-scheme-handler/#{own_name}"
          @runner.run("xdg-mime", "default", entry.basename, kind)
          refresh_desktop_entries(entry)
          @runner.run("xdg-mime", "query", "default", kind).out.strip == entry.basename.to_s
        end

        # `%u` says it takes an address, which some openers ask before they call it; the program reads none. The path goes
        # bare when it can: xdg-open with no desktop around it takes the quotes for a part of the name.
        def desktop_file
          path = program.expand_path.to_s
          <<~DESKTOP
            [Desktop Entry]
            Type=Application
            Version=1.5
            Name=#{@instance.name}
            Comment=Liga o #{@instance.name} quando a janela dele pede
            Exec=#{path.match?(%r{\A[\w./-]+\z}) ? path : desktop_quote(path)} %u
            Icon=#{desktop_string(@instance.current_dir.join("public/icon.png"))}
            NoDisplay=true
            Terminal=false
            StartupNotify=false
            MimeType=x-scheme-handler/#{own_name};
            #{Icon::DESKTOP_MARK}
          DESKTOP
        end

        # Desktops read a cache of who opens what, where there is one.
        def refresh_desktop_entries(entry) = @runner.run("update-desktop-database", entry.dirname)

        def forget_desktop_entry(name)
          entry = desktop_entry(name)
          return unless entry.file? && entry.read.include?(Icon::DESKTOP_MARK)

          forget_choice(name, @instance.config_home.join("mimeapps.list"))
          forget_choice(name, entry.dirname.join("mimeapps.list"))
          entry.delete
          refresh_desktop_entries(entry)
        end

        # `xdg-mime` has no way to take a choice back: its line, which names our address alone, leaves the owner's list.
        def forget_choice(name, list)
          lines = list.binread.lines
          kept = lines.reject { it.start_with?("x-scheme-handler/#{name}=") }
          list.binwrite(kept.join) unless kept == lines
        rescue SystemCallError
          nil
        end

        def register_key
          write_program
          args = "-d #{windows_quote(distribution)} -e #{windows_quote(program.expand_path)}"
          powershell(REGISTER_KEY, env: { "BRAIN3_ADDRESS" => own_name, "BRAIN3_MARK" => MARK, "BRAIN3_ARGS" => args }).ok?
        end

        def write_program
          draft = root.join("start.partial")
          draft.write(script)
          draft.chmod(0o700)
          File.rename(draft, program)
        end
    end
  end
end

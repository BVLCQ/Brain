# frozen_string_literal: true

require "fileutils"
require "securerandom"
require_relative "../constants"

module Brain
  module Launcher
    # What the app icon (Icon) and the window's address (StartLink) both need to leave something on the owner's desktop: a
    # macOS app bundle, PowerShell under WSL2, and each file format's quoting. Whoever includes it has `@instance` and `@runner`.
    module DesktopTools
      Error = Class.new(StandardError)

      # A login's PATH has Windows' folders under WSL2, and the service's own has not.
      WINDOWS_TOOLS = "/mnt/c/Windows/System32/WindowsPowerShell/v1.0"

      private
        # Written beside the target and put in its place whole, so a click never meets half an app.
        def write_bundle(target, plist:, executable:, script:, icns:)
          draft = target.dirname.join(".#{target.basename}.#{SecureRandom.hex(4)}")
          contents = draft.join("Contents")
          contents.join("MacOS").mkpath
          contents.join("Resources").mkpath
          contents.join("Info.plist").write(plist)
          contents.join("MacOS", executable).write(script)
          contents.join("MacOS", executable).chmod(0o755)
          contents.join("Resources/brain3.icns").binwrite(icns)
          FileUtils.rm_rf(target)
          File.rename(draft, target)
          # Finder reads the icon again when the bundle's date changes.
          FileUtils.touch(target)
        ensure
          FileUtils.rm_rf(draft) if draft&.exist?
        end

        # `extra` is a plist fragment of its own, for a key whose value is no string.
        def bundle_plist(entries, extra: nil)
          entries = {
            "CFBundleName" => @instance.name, "CFBundleDisplayName" => @instance.name, "CFBundleIconFile" => "brain3", "CFBundlePackageType" => "APPL",
            "CFBundleShortVersionString" => Constants::VERSION, "CFBundleVersion" => Constants::VERSION, "LSMinimumSystemVersion" => "14.0"
          }.merge(entries)

          <<~PLIST
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
            #{entries.map { |key, value| "  <key>#{key}</key>\n  <string>#{xml(value)}</string>" }.join("\n")}
              <key>NSHighResolutionCapable</key>
              <true/>
            #{extra}</dict>
            </plist>
          PLIST
        end

        def write_desktop_entry(target, text)
          target.dirname.mkpath
          draft = target.sub_ext(".#{SecureRandom.hex(4)}.partial")
          draft.write(text)
          draft.chmod(0o644)
          File.rename(draft, target)
        end

        # The service's environment does not carry the distribution's name; the address Windows gives its root does.
        def distribution
          named = @instance.env["WSL_DISTRO_NAME"].to_s
          named = @runner.run("wslpath", "-w", "/").out[/\A\\\\wsl[^\\]*\\([^\\\r\n]+)/, 1].to_s if named.empty?
          named.empty? ? raise(Error, "não sei o nome desta distribuição do WSL") : named
        end

        # Every value reaches the script through the environment (WSLENV), none inside it. PowerShell reads it as if it were typed: a block of several
        # lines runs only once an empty line comes after it, so one always does.
        def powershell(script, env: {})
          shared = [ @instance.env["WSLENV"], *env.keys ].compact.reject(&:empty?).join(":")
          @runner.run("powershell.exe", "-NoProfile", "-NonInteractive", "-Command", "-", stdin: "#{script}\n\n",
            env: env.merge("WSLENV" => shared, "PATH" => path_with(WINDOWS_TOOLS)), timeout: 60)
        end

        # The PATH with one more folder at its end, for a tool that is on no PATH.
        def path_with(folder) = [ @instance.env["PATH"], folder ].compact.reject(&:empty?).join(":")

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
          raise Error, "um caminho com aspas não cabe no Windows" if value.to_s.include?('"')

          value.to_s.match?(/\s/) ? %("#{value}") : value.to_s
        end
    end
  end
end

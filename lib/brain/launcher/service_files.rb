# frozen_string_literal: true

require "digest"

module Brain
  module Launcher
    # What the login service's file holds (the launchd agent on macOS, the systemd user unit on Linux and WSL2), and
    # `service.env`, which starts Brain where no service manager answers (spec/08 §2 step 5). This is the one place that says it:
    # script/install writes them with the words of the release it installs, and the updater with those of the release it brings, both
    # through that release's `bin/service-files`. That program is a promise to the updaters already installed (spec/08 §5, "The
    # interface"): read it there before changing anything here.
    #
    # It gives the text and touches nothing. Plain Ruby with nothing else of Brain's loaded, and bytes all through: a folder's name on
    # Linux may be in no encoding.
    class ServiceFiles
      SYSTEMS = %w[ macos linux ].freeze
      ROLES = %w[ service environment ].freeze
      FACTS = %w[ system label data_dir app_dir port ruby ].freeze
      DEFAULT_LABEL = "app.brain3.default"
      LOCALES = { "macos" => "en_US.UTF-8", "linux" => "C.UTF-8" }.freeze

      # What the files gained before an update brought them (P8-22), newest first, so one that an older installer wrote is still known
      # as Brain's. An update leaves the file of the version that runs, so a later change is not listed: one that had to stay is then a
      # version behind, no longer known, and stays until Brain is installed again (Updater::ServiceFiles, `other`).
      GAINED = [ %w[ ExitTimeOut ], %w[ BRAIN_DEMO ], %w[ BRAIN_PREVIEW BRAIN_PREVIEW_HOSTS ] ].freeze

      # The facts of `fingerprints`, which never change: two versions are compared by them.
      SAMPLE = { "label" => DEFAULT_LABEL, "data_dir" => "/data", "app_dir" => "/app", "port" => "8790", "ruby" => "/ruby/bin/ruby" }.freeze

      Unknown = Class.new(StandardError)

      class << self
        # From `name=value` words. A name it does not know is a newer caller's, and is let by.
        def from(words)
          facts = words.map { it.b.split("=", 2) }.select { |name, value| value && FACTS.include?(name) }.to_h
          missing = FACTS.reject { facts[it].to_s != "" }
          raise Unknown, "missing: #{missing.join(", ")}" if missing.any?
          raise Unknown, "unknown system" unless SYSTEMS.include?(facts["system"])
          raise Unknown, "a line break in a fact" if facts.values.any? { it.match?(/[\r\n\0]/n) }

          new(facts)
        end

        # The installed Brain's own, with the facts its installer used: they are in what it wrote. nil when `environment`, the text of
        # service.env as Service reads it, is not there or is of another data folder.
        def of(instance, environment)
          data_dir, port, path = environment.to_h.values_at("BRAIN_DATA_DIR", "PORT", "PATH")
          return unless data_dir && instance.same_data_dir?(data_dir)

          from([ "system=#{instance.macos? ? "macos" : "linux"}", "label=#{instance.label}", "data_dir=#{data_dir}", "app_dir=#{instance.spelled_app_dir}",
            "port=#{port}", "ruby=#{path.to_s[/\A[^:]+/]}/ruby" ])
        rescue Unknown
          nil
        end

        # The digest of each file this version writes, by system and role, for the release's SIZES.json: another version compares it with its
        # own, and knows whether the one that counts on its machine changes, with no package downloaded.
        def fingerprints
          SYSTEMS.to_h do |system|
            files = new(SAMPLE.merge("system" => system))
            [ system, ROLES.to_h { [ it, Digest::SHA256.hexdigest(files.text(it)) ] } ]
          end
        end
      end

      def initialize(facts)
        @facts = facts
      end

      def system = @facts.fetch("system")

      # The facts again, as `from` reads them.
      def words = FACTS.map { "#{it}=".b + @facts.fetch(it).b }

      def text(role, without: [])
        case role
        when "environment" then environment_file(without)
        when "service" then system == "macos" ? launchd_agent(without) : systemd_unit(without)
        else raise Unknown, "unknown file"
        end
      end

      # Whether `text` is what Brain wrote for these very facts, now or in an older version.
      def wrote?(role, text)
        (0..GAINED.size).any? { text(role, without: GAINED.first(it).flatten) == text.b }
      end

      private
        def fact(name) = @facts.fetch(name).b
        def current = "#{fact("app_dir")}/current".b
        def log = "#{fact("data_dir")}/log/brain.log".b

        # What the service runs with, and nothing of whoever installs. The preview's switch and hosts, and the demo's switch, are set empty, so
        # a session's never reaches Brain (#223): one that took itself for the demo would refuse its owner's work.
        def environment(without)
          { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => fact("data_dir"), "PORT" => fact("port"), "BINDING" => "127.0.0.1", "SOLID_QUEUE_IN_PUMA" => "1",
            "BOOTSNAP_CACHE_DIR" => "#{fact("data_dir")}/tmp/cache", "PIDFILE" => "#{fact("data_dir")}/tmp/server.pid",
            "PATH" => "#{fact("ruby").delete_suffix("/ruby")}:/usr/bin:/bin:/usr/sbin:/sbin", "LANG" => LOCALES.fetch(system),
            "BRAIN_PREVIEW" => "", "BRAIN_PREVIEW_HOSTS" => "", "BRAIN_DEMO" => "" }.except(*without)
        end

        # A service whose name is not the default is named here too, for the launcher (Instance#label).
        def environment_file(without)
          lines = environment(without).map { |name, value| "#{name}=#{value}\n".b }
          lines << "BRAIN_SERVICE=#{fact("label")}\n".b unless fact("label") == DEFAULT_LABEL
          lines.join
        end

        # ExitTimeOut is the whole stop: the phone's address goes in ten seconds at most, and the queue in five (Brain::PhonePort::REST).
        def launchd_agent(without)
          variables = environment(without).map { |name, value| "    <key>#{name}</key>\n    <string>#{xml(value)}</string>\n".b }.join
          stop = without.include?("ExitTimeOut") ? "" : "  <key>ExitTimeOut</key>\n  <integer>25</integer>\n"
          [ %(<?xml version="1.0" encoding="UTF-8"?>\n),
            %(<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n),
            "<plist version=\"1.0\">\n<dict>\n  <key>Label</key>\n  <string>#{xml(fact("label"))}</string>\n",
            "  <key>ProgramArguments</key>\n  <array>\n    <string>#{xml(fact("ruby"))}</string>\n    <string>#{xml("#{current}/bin/rails")}</string>\n    <string>server</string>\n  </array>\n",
            "  <key>WorkingDirectory</key>\n  <string>#{xml(current)}</string>\n",
            "  <key>EnvironmentVariables</key>\n  <dict>\n", variables, "  </dict>\n",
            "  <key>RunAtLoad</key>\n  <true/>\n  <key>KeepAlive</key>\n  <dict>\n    <key>SuccessfulExit</key>\n    <false/>\n  </dict>\n", stop,
            "  <key>ProcessType</key>\n  <string>Interactive</string>\n",
            "  <key>StandardOutPath</key>\n  <string>#{xml(log)}</string>\n  <key>StandardErrorPath</key>\n  <string>#{xml(log)}</string>\n</dict>\n</plist>\n" ].map(&:b).join
        end

        def systemd_unit(without)
          variables = environment(without).map { |name, value| "Environment=#{quoted("#{name}=#{value}")}\n".b }.join
          [ "[Unit]\nDescription=Brain 3\n\n[Service]\nType=simple\nWorkingDirectory=#{specifiers(current)}\n", variables,
            "ExecStart=#{started(fact("ruby"))} #{started("#{current}/bin/rails")} server\nRestart=on-failure\nRestartSec=5\n",
            "StandardOutput=append:#{specifiers(log)}\nStandardError=append:#{specifiers(log)}\n\n[Install]\nWantedBy=default.target\n" ].map(&:b).join
        end

        def xml(value) = value.b.gsub(/[&<>"]/n, "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", '"' => "&quot;")

        # systemd expands %-specifiers in these settings; it takes quotes off only in ExecStart= and Environment=.
        def specifiers(value) = value.b.gsub("%", "%%")

        def quoted(value) = %("#{value.b.gsub(/[\\"%]/n, "\\" => "\\\\", '"' => '\"', "%" => "%%")}").b

        # ExecStart= also expands $VARIABLES, so a literal $ is written $$.
        def started(value) = quoted(value).gsub("$", "$$")
    end
  end
end

# frozen_string_literal: true

module Brain
  module Demo
    # What a demo's programs are told, and nothing else: they start with none of this process's environment, so no key, token,
    # data folder, memory server or agent folder of the owner's reaches them, whatever it is called (spec/08 §4). What passes is
    # where Ruby's libraries are and the zone; the home, the scratch folder and the data are the demo's own.
    #
    # Its PATH is a folder of its own with TOOLS and nothing else. A `launchctl` or a `systemctl` from
    # the demo could start, stop or restart the owner's Brain: there is none to be found, nor an
    # opener, an installer or an agent, whichever code asks and whoever writes it later (test/static/demo_programs_test.rb).
    module Environment
      SYSTEM_PATH = "/usr/bin:/bin:/usr/sbin:/sbin"
      TOOLS = %w[ df ps ].freeze
      PASSED = %w[ GEM_HOME GEM_PATH BUNDLE_PATH BUNDLE_DEPLOYMENT BUNDLE_WITHOUT BUNDLE_FROZEN TZ ].freeze

      module_function

      # The demo's PATH: a link to each tool where this system has it.
      def lay_out_programs(folder)
        folder.programs.mkdir(0o700)
        TOOLS.each do |tool|
          found = SYSTEM_PATH.split(":").map { File.join(it, tool) }.find { File.executable?(it) }
          folder.programs.join(tool).make_symlink(found) if found
        end
      end

      def passed = ENV.to_h.slice(*PASSED).merge("PATH" => SYSTEM_PATH, "LANG" => "C.UTF-8")

      # The supervisor's, from which it makes its children's.
      def supervisor(folder) = passed.merge("HOME" => folder.home.to_s, "TMPDIR" => folder.scratch.to_s)

      def rails(folder, port: nil)
        environment = supervisor(folder).merge("RAILS_ENV" => "production", "BRAIN_DEMO" => "1", "PATH" => folder.programs.to_s,
          "BRAIN_DATA_DIR" => folder.data.to_s, "BOOTSNAP_CACHE_DIR" => folder.scratch.join("cache").to_s)
        # Only a preview reads packages, and its data folder has the one it was given.
        environment["BRAIN_CORE_ONLY"] = "1" unless folder.previewed
        return environment unless port

        environment.merge("PORT" => port.to_s, "BINDING" => "127.0.0.1", "PIDFILE" => folder.scratch.join("server.pid").to_s,
          "SOLID_QUEUE_IN_PUMA" => "1", "SOLID_QUEUE_SKIP_RECURRING" => "1")
      end
    end
  end
end

require "test_helper"
require "open3"

# What the login service's file and service.env hold, and the program through which an installer, and the updater of an older Brain, ask this
# version for them (spec/08 §5, "The interface"). What is held here is a promise to copies of Brain that no later version can change.
class Brain::Launcher::ServiceFilesTest < ActiveSupport::TestCase
  Files = Brain::Launcher::ServiceFiles

  ODD = "/a b/ç & <x> \"q\" 'z' %h $HOME \\n/é".b.freeze

  test "writes the launchd agent" do
    assert_equal <<~PLIST, text("service", system: "macos")
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
        <key>Label</key>
        <string>app.brain3.default</string>
        <key>ProgramArguments</key>
        <array>
          <string>/ruby/bin/ruby</string>
          <string>/app/current/bin/rails</string>
          <string>server</string>
        </array>
        <key>WorkingDirectory</key>
        <string>/app/current</string>
        <key>EnvironmentVariables</key>
        <dict>
      #{variables("macos").map { |name, value| "    <key>#{name}</key>\n    <string>#{value}</string>" }.join("\n")}
        </dict>
        <key>RunAtLoad</key>
        <true/>
        <key>KeepAlive</key>
        <dict>
          <key>SuccessfulExit</key>
          <false/>
        </dict>
        <key>ExitTimeOut</key>
        <integer>25</integer>
        <key>ProcessType</key>
        <string>Interactive</string>
        <key>StandardOutPath</key>
        <string>/data/log/brain.log</string>
        <key>StandardErrorPath</key>
        <string>/data/log/brain.log</string>
      </dict>
      </plist>
    PLIST
  end

  test "writes the systemd user unit" do
    assert_equal <<~UNIT, text("service", system: "linux")
      [Unit]
      Description=Brain 3

      [Service]
      Type=simple
      WorkingDirectory=/app/current
      #{variables("linux").map { |name, value| %(Environment="#{name}=#{value}") }.join("\n")}
      ExecStart="/ruby/bin/ruby" "/app/current/bin/rails" server
      Restart=on-failure
      RestartSec=5
      StandardOutput=append:/data/log/brain.log
      StandardError=append:/data/log/brain.log

      [Install]
      WantedBy=default.target
    UNIT
  end

  test "writes service.env, with the service's name only when it is not the one every folder had" do
    lines = variables("linux").map { |name, value| "#{name}=#{value}\n" }.join
    assert_equal lines, text("environment", system: "linux")
    assert_equal "#{lines}BRAIN_SERVICE=app.brain3.0a1b\n", text("environment", system: "linux", label: "app.brain3.0a1b")
  end

  test "writes a folder with any character in it so that each system reads it back whole" do
    agent = text("service", system: "macos", data_dir: "#{ODD}/data", app_dir: "#{ODD}/app")
    read = REXML::Document.new(agent.dup.force_encoding("UTF-8")).get_elements("//dict/string").map(&:text)
    assert_includes read, "#{ODD}/app/current".dup.force_encoding("UTF-8")

    unit = text("service", system: "linux", app_dir: "#{ODD}/app")
    assert_includes unit, %(ExecStart="/ruby/bin/ruby" "/a b/ç & <x> \\"q\\" 'z' %%h $$HOME \\\\n/é/app/current/bin/rails" server).b
    assert_includes unit, "WorkingDirectory=/a b/ç & <x> \"q\" 'z' %%h $HOME \\n/é/app/current\n".b
  end

  # The updaters already installed ask with these very words, run it as this, and start whatever version under whatever version's file.
  test "answers the call that was promised, on a Ruby with no gems and with facts it does not know" do
    %w[ macos linux ].product(%w[ service environment ]).each do |system, role|
      out, err, status = program(role, "system=#{system}", "label=app.brain3.default", "data_dir=/data", "app_dir=/app", "port=8790", "ruby=/ruby/bin/ruby", "of_the_future=1")
      assert status.success?, err
      assert_equal text(role, system:).b, out.b
      assert_includes out, "/data"
      assert_match(%r{/ruby/bin/ruby.+/app/current/bin/rails.+server}m, out) if role == "service"
    end
  end

  test "says nothing on standard output, and fails, when it cannot answer" do
    good = Files::SAMPLE.map { |name, value| "#{name}=#{value}" }
    [ [ "service" ], [ "service", *good ], [ "another", *good, "system=macos" ], [ "service", *good, "system=windows" ], [ "service", *good, "system=linux", "port=1\nUser=root" ] ].each do |words|
      out, err, status = program(*words)
      assert_equal [ "", 1 ], [ out, status.exitstatus ], words.inspect
      assert_match(/\Aservice-files: /, err)
    end
  end

  test "keeps the facts the digests are made from, which other versions compare theirs with" do
    assert_equal({ "label" => "app.brain3.default", "data_dir" => "/data", "app_dir" => "/app", "port" => "8790", "ruby" => "/ruby/bin/ruby" }, Files::SAMPLE)
    said = %w[ macos linux ].to_h { |system| [ system, %w[ service environment ].to_h { |role| [ role, Digest::SHA256.hexdigest(text(role, system:)) ] } ] }
    assert_equal said, Files.fingerprints
    assert_equal 4, said.values.flat_map(&:values).uniq.size
  end

  test "knows every text an installer of Brain has written, and no other" do
    files = Files.new(Files::SAMPLE.merge("system" => "macos"))
    older = [ [], %w[ ExitTimeOut ], %w[ ExitTimeOut BRAIN_DEMO ], %w[ ExitTimeOut BRAIN_DEMO BRAIN_PREVIEW BRAIN_PREVIEW_HOSTS ] ].map { files.text("service", without: it) }
    assert_equal 4, older.uniq.size
    assert older.all? { files.wrote?("service", it) }
    assert_not files.wrote?("service", older.first.sub("<integer>25", "<integer>60"))
    assert_not files.wrote?("service", files.text("environment"))
  end

  # /home is a link on some systems, and the updater may know the folder by its real address.
  test "takes the app folder as the installer spelled it, and only when it is the same one" do
    Dir.mktmpdir do |root|
      home = Pathname(root).realpath.join("home").tap(&:mkpath)
      File.symlink(home, linked = home.dirname.join("linked"))
      home.join("app/current").mkpath
      %w[ darwin24 linux-gnu ].each do |host_os|
        instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => home.join("data").to_s, "BRAIN_APP_DIR" => home.join("app").to_s }, home:, host_os:, kernel_release: "6.8.0")
        environment = { "BRAIN_DATA_DIR" => home.join("data").to_s, "PORT" => "8791", "PATH" => "/ruby/bin:/usr/bin" }
        { linked.join("app") => linked.join("app"), home.join("another") => home.join("app") }.each do |written, taken|
          file = instance.service_file("app.brain3.default").tap { it.dirname.mkpath }
          file.binwrite(text("service", system: instance.macos? ? "macos" : "linux", data_dir: home.join("data").to_s, app_dir: written.to_s))
          assert_includes Files.of(instance, environment).words, "app_dir=#{taken}"
        end
      end
    end
  end

  private
    def text(role, **facts) = Files.new(Files::SAMPLE.merge(facts.transform_keys(&:to_s))).text(role)

    def variables(system)
      { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => "/data", "PORT" => "8790", "BINDING" => "127.0.0.1", "SOLID_QUEUE_IN_PUMA" => "1",
        "BOOTSNAP_CACHE_DIR" => "/data/tmp/cache", "PIDFILE" => "/data/tmp/server.pid", "PATH" => "/ruby/bin:/usr/bin:/bin:/usr/sbin:/sbin",
        "LANG" => { "macos" => "en_US.UTF-8", "linux" => "C.UTF-8" }.fetch(system), "BRAIN_PREVIEW" => "", "BRAIN_PREVIEW_HOSTS" => "", "BRAIN_DEMO" => "" }
    end

    def program(*words)
      Open3.capture3({ "PATH" => ENV.fetch("PATH"), "LC_ALL" => "C" }, RbConfig.ruby, "--disable-gems", Rails.root.join("bin/service-files").to_s, *words, unsetenv_others: true)
    end
end

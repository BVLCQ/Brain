require "test_helper"
require "support/free_ports"
require "open3"

# The start of an installed Brain, by its real `bin/rails server` on a data folder of its own: Puma knows the phone's port only after
# Rails has loaded, so an address that is on is judged once the server is up, and stays when nothing changed (ADR-0035 item 2).
class Phone::StartTest < ActiveSupport::TestCase
  include FreePorts

  # What the test-only extensions' ways are asked, in the server's own process.
  WAYS = <<~RUBY.freeze
    require "#{Rails.root.join("config/boot")}"
    require "active_support"
    ActiveSupport.on_load(:after_initialize) do
      I18n.load_path.concat(Dir["#{Rails.root.join("test/fixtures/files/extensions")}/*/config/locales/*.yml"])
      I18n.reload!
      Brain::Extensions.load_official
      Brain::Extensions::Loader.new(Brain::Extensions.registry).load(Rails.root.join("test/fixtures/files/extensions"))
      { "batches" => Batches, "caderno" => Caderno }.each do |name, extension|
        Extension.find_by(name:) || Extension.create!(name:, version: "1.0.0", enabled: true).then do |row|
          Current.set(presence: "owner", via: "ui") { row.phone_way_opened("https://padaria-demo.rede.example") } if name == "batches"
        end
        asked = ->(what) { File.write(File.join(ENV["BRAIN_DATA_DIR"], "asked"), "\#{name} \#{what}\\n", mode: "a") }
        extension.const_set(:PhoneWay, Class.new do
          define_singleton_method(:turn_off) { asked.call("off") }
          define_singleton_method(:turn_on) { |port:| asked.call("on") && "https://padaria-demo.rede.example" }
        end)
      end
    end
  RUBY

  setup do
    @data = Pathname(Dir.mktmpdir("brain-start"))
    @data.join("ways.rb").write(WAYS)
    @first = free_run
    output, status = Open3.capture2e(environment, "bin/rails", "db:prepare", chdir: Rails.root.to_s)
    assert status.success?, output
  end

  teardown { FileUtils.rm_rf(@data) }

  test "a start on the same port keeps the way, a clean stop takes its address down for the next start to put up, and another port ends it" do
    way = @data.join("phone-way.json").tap { it.write({ extension: "batches", address: "https://padaria-demo.rede.example", door: @first }.to_json) }
    # One a cut left on: that it was asked for says the start has settled.
    @data.join("phone-way-leaving-caderno.json").write({ extension: "caderno", address: nil, door: @first }.to_json)
    serving do
      wait_until { asked.any? }
      assert_equal [ "caderno off" ], asked
      assert way.exist?, "the way is as he left it"
    end
    assert_equal [ "caderno off", "batches off" ], asked, "the stop took it down"
    assert_equal [ "phone-way-resting.json" ], @data.glob("phone-way*").map { it.basename.to_s }

    serving { wait_until { way.exist? } }
    assert_equal [ "batches on", "batches off" ], asked.last(2)

    held = TCPServer.new("127.0.0.1", @first)
    serving { wait_until { asked.size == 5 && @data.glob("phone-way*").empty? } }
    assert_equal [ "batches off", "batches off" ], asked.last(2)
    assert_empty @data.glob("phone-way*")
  ensure
    held&.close
  end

  private
    def environment
      { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => @data.to_s, "SECRET_KEY_BASE" => "0" * 64, "PORT" => (@first + LANE - 1).to_s, "BRAIN_PHONE_PORT" => @first.to_s,
        "PIDFILE" => @data.join("pid").to_s, "BRAIN_DEMO" => nil, "BRAIN_PREVIEW" => nil, "BINDING" => "127.0.0.1", "SOLID_QUEUE_IN_PUMA" => nil, "WEB_CONCURRENCY" => nil }
    end

    def asked = @data.join("asked").then { it.exist? ? it.readlines(chomp: true) : [] }

    def serving
      log = @data.join("log").to_s
      pid = Process.spawn(environment.merge("RUBYOPT" => [ ENV["RUBYOPT"], "-r#{@data.join("ways.rb")}" ].compact.join(" ")), "bin/rails", "server", chdir: Rails.root.to_s, out: log, err: log)
      yield
      assert_match(/Listening on http:\/\/127\.0\.0\.1:#{@first + LANE - 1}/, File.read(log))
    ensure
      if pid
        Process.kill("TERM", pid)
        Process.wait(pid)
      end
    end

    def wait_until
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 45
      sleep 0.2 until yield || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      assert yield, @data.join("log").read.last(3_000)
    end
end

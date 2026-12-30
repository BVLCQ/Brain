require "test_helper"
require_relative "../support/login_service"

# Desinstalar (spec/08 §9): the owner's choice, checked, recorded and handed to the detached uninstaller. The owner's
# alone, in person; the data folder stays unless he ticks it and types its name. The uninstaller never runs here: a
# fake spawner records what would have started.
class UninstallTest < ActiveSupport::TestCase
  include DiskFixtures, TaskTestHelper

  setup do
    @data_dir = Pathname(Dir.mktmpdir("dados-da-padaria-"))
    @previous_data_dir, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], @data_dir.to_s
    @spawned = []
    @defaults = [ Uninstall.spawner, Uninstall.availability, Uninstall.systemd, Uninstall.launcher ]
    Uninstall.spawner = ->(argv, env:) { @spawned << [ argv.map(&:to_s), env ] }
    Uninstall.availability = -> { true }
    Uninstall.systemd = -> { false }
    data_dir = @data_dir
    Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data_dir.to_s }, home: data_dir) }
  end

  teardown do
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd, Uninstall.launcher = @defaults
    @previous_data_dir ? ENV["BRAIN_DATA_DIR"] = @previous_data_dir : ENV.delete("BRAIN_DATA_DIR")
    FileUtils.rm_rf(@data_dir)
  end

  test "starts the uninstaller with what the owner ticked, keeping the data, and records it" do
    uninstall = Uninstall.new(items: %w[ versions service icon command ])

    assert acting_as(:owner) { uninstall.save }

    argv, env = @spawned.sole
    assert_equal [ RbConfig.ruby ], argv.first(1)
    assert argv.last.end_with?("current/lib/brain/launcher/uninstaller.rb")
    assert_equal({ "items" => %w[ service icon command versions ], "confirmation" => nil }, ticket.except("at"))
    assert_equal 0o600, @data_dir.join("tmp/uninstall-ticket.json").stat.mode & 0o777
    assert_equal @data_dir.to_s, env["BRAIN_DATA_DIR"]
    assert_empty env.keys - Uninstall::ENVIRONMENT
    event = Event.find_by!(action: "uninstall_started")
    assert_equal [ "owner", { "items" => %w[ service icon command versions ], "delete_data" => false } ], [ event.presence, event.particulars ]
    assert @data_dir.exist?
  end

  test "hands the typed folder name on when the owner asks to delete the data" do
    acting_as(:owner) { Uninstall.new(items: %w[ service ], delete_data: true, confirmation: @data_dir.basename.to_s).save }

    assert_equal @data_dir.basename.to_s, ticket["confirmation"]
    assert_equal 1, @spawned.size
  end

  test "keeps the data folder unless its exact name is typed" do
    [ "", "Brain", @data_dir.basename.to_s.upcase, "#{@data_dir.basename} ", "#{@data_dir.basename}x" ].each do |typed|
      uninstall = Uninstall.new(items: %w[ service ], delete_data: true, confirmation: typed)

      assert_not acting_as(:owner) { uninstall.save }, typed.inspect
      assert_equal [ "Para apagar os dados, digite o nome da pasta de dados: #{@data_dir.basename}." ], uninstall.errors.full_messages
    end
    assert_empty @spawned
    assert_not @data_dir.join("tmp/uninstall-ticket.json").exist?
    assert_empty Event.where(action: "uninstall_started")
  end

  test "asks for something to remove, and for the service with the versions or the data" do
    nothing = Uninstall.new(items: [ "", "agents" ])
    assert_not acting_as(:owner) { nothing.save }
    assert_equal [ "Marque pelo menos um item." ], nothing.errors.full_messages

    versions = Uninstall.new(items: %w[ versions ])
    assert_not acting_as(:owner) { versions.save }
    assert_match(/remova também o serviço/, versions.errors.full_messages.sole)
    assert_empty @spawned
  end

  test "refuses an agent, an agent relaying the owner and an unattended run, starting nothing" do
    { agent: Brain::Error::GateRequired, relay: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_raises(refusal, who.to_s) { acting_as(who) { Uninstall.new(items: %w[ icon ]).save } }
    end
    assert_raises(Brain::Error::ForbiddenPresence) { Uninstall.new(items: %w[ icon ]).save }

    assert_empty @spawned
    assert_empty Event.where(action: "uninstall_started")
  end

  test "says there is nothing to uninstall where Brain was not installed" do
    Uninstall.availability = -> { false }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Uninstall.new(items: %w[ icon ]).save } }
    assert_equal "Este Brain não foi instalado nesta máquina: não há serviço, ícone ou versões a remover.", error.message
    assert_empty @spawned
  end

  test "runs the uninstaller as a unit of its own under systemd, so stopping Brain's unit does not stop it" do
    Uninstall.systemd = -> { true }
    data_dir = @data_dir
    Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data_dir.to_s }, home: data_dir, host_os: "linux-gnu", kernel_release: "6.8") }

    acting_as(:owner) { Uninstall.new(items: %w[ service ]).save }

    argv = @spawned.sole.first
    assert_equal [ "systemd-run", "--user", "--collect", "--quiet" ], argv.first(4)
    assert_includes argv, "--setenv=BRAIN_DATA_DIR=#{@data_dir}"
    assert argv.last.end_with?("lib/brain/launcher/uninstaller.rb")
  end

  test "asks about, hands on and records only what is this Brain's to remove, and stops it all the same" do
    unit = Uninstall.launcher.call.then { it.macos? ? it.launchd_plist : it.systemd_unit }
    unit.dirname.mkpath
    unit.write(LoginService.file(@data_dir.join("outra"), macos: Uninstall.launcher.call.macos?))
    uninstall = Uninstall.new(items: Uninstall::ITEMS)

    assert_equal [ %w[ service icon command ], %w[ icon command ] ], [ uninstall.offered, uninstall.going ]
    assert acting_as(:owner) { uninstall.save }
    assert_equal %w[ service icon command ], ticket["items"]
    assert_equal({ "items" => %w[ icon command ], "delete_data" => false, "kept" => %w[ service versions ] }, Event.find_by!(action: "uninstall_started").particulars)

    versions = Uninstall.new(items: %w[ versions ])
    assert_not acting_as(:owner) { versions.save }
    assert_equal [ "Marque pelo menos um item." ], versions.errors.full_messages
  end

  test "starts and records nothing while the service's file cannot be read, whatever is asked, and names the reinstall" do
    unit = Uninstall.launcher.call.then { it.macos? ? it.launchd_plist : it.systemd_unit }
    unit.dirname.mkpath
    unit.write("cortado")
    [ { items: Uninstall::ITEMS }, { items: %w[ icon ] }, { items: %w[ service ], delete_data: true, confirmation: @data_dir.basename.to_s }, {} ].each do |asked|
      uninstall = Uninstall.new(**asked)
      assert_no_difference -> { Event.count } do
        assert_not acting_as(:owner) { uninstall.save }, asked.inspect
      end
      assert_match(/não consegue ler o arquivo do serviço de login.*reinstalar o Brain/, uninstall.errors.full_messages.sole)
    end
    assert_empty @spawned
    assert_not @data_dir.join("tmp/uninstall-ticket.json").exist?
  end

  test "takes the phones' address back before it starts, when Brain itself goes, and says so when it cannot" do
    asked = []
    just_before(Phone::Way, :turn_off) { asked << @spawned.size }
    acting_as(:owner) { Uninstall.new(items: %w[ icon ]).save }
    assert_empty asked, "Brain stays"

    uninstall = Uninstall.new(items: %w[ service ])
    acting_as(:owner) { uninstall.save }
    assert_equal [ 1 ], asked, "before the second uninstaller"
    assert_empty uninstall.addresses_left

    @data_dir.join("phone-way.json").write({ extension: "tailscale", address: "https://padaria-demo.rede.example:8840", door: 8840 }.to_json)
    uninstall = Uninstall.new(items: %w[ service ])
    acting_as(:owner) { uninstall.save }
    assert_equal [ Extension::Natives.title_of("tailscale") ], uninstall.addresses_left, "no Tailscale here to ask"
    assert_nil Phone::Way.open
    assert_equal 3, @spawned.size, "and Brain goes all the same"
  end

  test "is irreversible, with its reason" do
    acting_as(:owner) { Uninstall.new(items: %w[ icon ]).save }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Event.find_by!(action: "uninstall_started").undo } }
    assert_includes error.message, "os dados apagados só voltam de um backup"
  end

  private
    def ticket = JSON.parse(@data_dir.join("tmp/uninstall-ticket.json").read)
end

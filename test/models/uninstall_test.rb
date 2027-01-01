require "test_helper"
require_relative "../support/login_service"
require_relative "../support/fake_docker"

# Desinstalar (spec/08 §9): the owner's choice, checked, recorded and handed to the detached uninstaller. The owner's
# alone, in person; the data folder stays unless he ticks it and types its name. The uninstaller never runs here: a
# fake spawner records what would have started.
class UninstallTest < ActiveSupport::TestCase
  include ConnectedAgent, DiskFixtures, TaskTestHelper

  setup do
    @data_dir = Pathname(Dir.mktmpdir("dados-da-padaria-"))
    %w[ master.key credentials.yml.enc ].each { @data_dir.join(it).write("da padaria demo") }
    @machine = FakeRuntimeMachine.new(data_dir: @data_dir)
    @docker = FakeDocker.new(@machine)
    Memory::Runtime.machine = @machine
    @previous_data_dir, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], @data_dir.to_s
    @spawned = []
    @defaults = [ Uninstall.spawner, Uninstall.availability, Uninstall.systemd, Uninstall.launcher ]
    Uninstall.spawner = ->(argv, env:) { @spawned << [ argv.map(&:to_s), env ] }
    Uninstall.availability = -> { true }
    Uninstall.systemd = -> { false }
    data_dir, home = @data_dir, (@home = Pathname(Dir.mktmpdir("casa-da-padaria-")))
    Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data_dir.to_s }, home:) }
  end

  teardown do
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd, Uninstall.launcher = @defaults
    @previous_data_dir ? ENV["BRAIN_DATA_DIR"] = @previous_data_dir : ENV.delete("BRAIN_DATA_DIR")
    FileUtils.rm_rf([ @data_dir, @home ])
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
    nothing = Uninstall.new(items: [ "", "outra-coisa" ])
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
    uninstall = Uninstall.new(items: Uninstall::DETACHED)

    assert_equal [ %w[ service icon command agents ], %w[ icon command ] ], [ uninstall.offered, uninstall.going ]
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

  test "takes the agents' entries, then the memory, before the ticket, and hands the uninstaller only what is its own" do
    serve
    connect_agent
    seen = []
    @docker.before = ->(argv) { seen << [ harnesses(:claude_code).reload.connected?, Event.exists?(action: "uninstall_started"), ticket?, @spawned.size ] if argv.first == "rm" }
    uninstall = Uninstall.new(items: Uninstall::ITEMS)

    assert_equal [ Uninstall::ITEMS, Uninstall::ITEMS ], [ uninstall.offered, uninstall.going ]
    assert acting_as(:owner) { uninstall.save }

    assert_equal [ [ false, true, false, 0 ] ], seen
    assert_equal [ Uninstall::ITEMS, [], nil, true ], [ uninstall.going, uninstall.left, uninstall.note, uninstall.memory_kept? ]
    assert_equal [ %w[ service icon command versions ], [], FakeDocker::FIRST ], [ ticket["items"], @docker.containers, @docker.volumes ]
    assert_not_empty Memory::Document.all, "the volumes are there for the next install"
  end

  test "takes the memory's volumes with his data, and Brain no longer says that the server has them" do
    serve
    assert acting_as(:owner) { Uninstall.new(items: %w[ service memory ], delete_data: true, confirmation: @data_dir.basename.to_s).save }

    assert_equal [ [], [], 0 ], [ @docker.containers, @docker.volumes, Memory::Document.count ]
  end

  test "notes down the texts that another Brain's server may have, when the data goes" do
    serve
    @docker.containers.sole.folder = "/outra/pasta"
    asked = { items: %w[ service ], confirmation: @data_dir.basename.to_s }

    kept, deleted = [ false, true ].map { |delete_data| Uninstall.new(**asked, delete_data:).tap { |uninstall| assert acting_as(:owner) { uninstall.save } } }

    assert_equal [ [], nil ], [ kept.left, kept.note ]
    assert_equal %i[ volumes_in_use ], deleted.left.map(&:key)
    [ FakeDocker::FIRST.first, "brain3-hindsight, da pasta /outra/pasta" ].each { assert_includes File.read(deleted.note), it }
    assert_equal [ 1, FakeDocker::FIRST ], [ @docker.containers.size, @docker.volumes ]
  end

  # P5-14: what went to a server that is not Brain's is out of an uninstall's reach, so it says where, and by which name.
  test "says that what went to his other memory server stays there, and notes it down when the data goes" do
    MemorySetup.create!(mode: "embed", consents: { "server" => { "at" => "2026-12-14T10:00:00-03:00", "url" => "https://memoria.forno-demo.example", "bank" => "brain-0123456789ab", "here" => { "mode" => "embed" } } })
    asked = { items: %w[ service ], confirmation: @data_dir.basename.to_s }

    kept, deleted = [ false, true ].map { |delete_data| Uninstall.new(**asked, delete_data:).tap { |uninstall| assert acting_as(:owner) { uninstall.save } } }

    assert_includes kept.always_staying, :other_server
    assert_nil kept.note
    [ "memoria.forno-demo.example", "brain-0123456789ab" ].each { assert_includes File.read(deleted.note), it }
  end

  test "keeps the texts and the agents that may be another Brain's, by what the uninstaller found on this computer" do
    command = Uninstall.launcher.call.command_path
    command.dirname.mkpath
    command.write(LoginService.command(@home.join("outra")))
    serve
    Brain::Cli::SkillInstall.new(agent: "cursor", home: @harness_machine.root).call
    uninstall = Uninstall.new(items: %w[ service memory agents ], delete_data: true, confirmation: @data_dir.basename.to_s)
    assert_equal :other, uninstall.staying["command"]
    assert uninstall.memory_keeps_volumes?

    assert acting_as(:owner) { uninstall.save }

    assert_equal [ [], FakeDocker::FIRST ], [ @docker.containers, @docker.volumes ]
    assert_equal %i[ agent_of_another volumes_unsure ], uninstall.left.map(&:key)
    assert_path_exists File.join(@harness_machine.root, ".cursor/skills/brain3/SKILL.md")
  end

  test "takes nothing away when the uninstaller would refuse, whatever for" do
    serve
    connect_agent
    data_dir, home, app = @data_dir, @home, nil
    env = -> { { "BRAIN_DATA_DIR" => data_dir.to_s, "BRAIN_APP_DIR" => app }.compact }
    Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: env.call, home:) }
    asked = { items: Uninstall::ITEMS, delete_data: true, confirmation: @data_dir.basename.to_s }
    refused = ->(why) do
      uninstall = Uninstall.new(**asked)
      assert_not acting_as(:owner) { uninstall.save }, why
      assert_match(why, uninstall.errors.full_messages.sole)
      assert_equal [ 1, true, [], false ], [ @docker.containers.size, harnesses(:claude_code).reload.connected?, @spawned, ticket? ], why
    end

    app = home.to_s
    refused.(/A pasta das versões deste Brain também é uma pasta sua/)
    app = nil

    @data_dir.join("service.env").write("PORT=8790\n")
    asked_of = []
    Uninstall.runner = -> { FakeLauncherRunner.new { |argv, *| asked_of << argv.first; true } }
    refused.(/não consegue ler o arquivo do serviço de login/)
    assert_equal %w[ launchctl systemctl ].intersection(asked_of), asked_of.uniq
    Uninstall.runner = -> { FakeLauncherRunner.new }

    full = -> { just_before(File, :open) { |path, *| full.call; raise Errno::ENOSPC if path.to_s.include?("uninstall-ticket") } }
    full.call
    refused.(/não consegue gravar na pasta de dados agora.*Nada saiu/)
  end

  test "stops the local decider with the service, forgets the terminal with the command, and leaves each with its own" do
    token = acting_as(:owner) { AccessToken.issue(scopes: %w[ read ], name: "Terminal da padaria") }.token
    terminal = Pathname(@harness_machine.root).join(".config/brain/cli.json").tap { it.dirname.mkpath && it.write({ token: }.to_json) }
    decider = Memory::Runtime.new.decider
    @machine.decider_installed!
    @machine.processes = [ Memory::Runtime::Machine::ProcessEntry.new(pid: 41, command: "python #{Memory::Runtime::Mlx::LAUNCHER_MARK} #{decider.model_dir} 8870") ]
    File.open(decider.server_lock, File::RDWR | File::CREAT) do |held|
      held.flock(File::LOCK_EX)
      @machine.open_pids_by_path = { decider.server_lock.to_s => [ 41 ] }
      @machine.on_stop = ->(_) { held.flock(File::LOCK_UN) }

      kept = Uninstall.new(items: %w[ icon ])
      assert acting_as(:owner) { kept.save }
      assert_equal [ true, "~/.config/brain/cli.json", false ], [ @machine.stopped_pids.empty?, kept.terminal, kept.stops? ]

      gone = Uninstall.new(items: %w[ service command ])
      assert acting_as(:owner) { gone.save }
      assert_equal [ [ 41 ], nil, false ], [ @machine.stopped_pids, gone.terminal, terminal.exist? ]
    end
  end

  test "writes over the note of an uninstall before, for him alone, the phones' address in it, and takes it away with nothing to say" do
    note = Uninstall.launcher.call.logs_dir.tap(&:mkpath).join(Uninstall::NOTE)
    note.write("velha")
    note.chmod(0o644)
    @data_dir.join("phone-way.json").write({ extension: "tailscale", address: "https://padaria-demo.rede.example:8840", door: 8840 }.to_json)
    assert acting_as(:owner) { Uninstall.new(items: %w[ service ]).save }
    assert_equal 0o600, note.stat.mode & 0o777
    assert_match(/\AO que ficou.*o endereço por onde eles vinham.*#{Extension::Natives.title_of("tailscale")}/m, note.read)

    @data_dir.glob("phone-way*").each(&:delete)
    connect_agent
    script = Pathname(@harness_machine.root).join(".config/brain/hooks/recall.sh")
    script.write("#{script.read}# minha linha\n")
    assert acting_as(:owner) { Uninstall.new(items: %w[ service agents ]).save }
    assert_match(/\AO que saiu dos seus agentes.*recall\.sh/m, note.read)

    assert acting_as(:owner) { Uninstall.new(items: %w[ service ]).save }
    assert_empty note.dirname.children
  end

  test "speaks of the copies of the backup there are, by where they are" do
    said = -> { Uninstall.new.then { [ it.backups_inside?, (it.always_staying & %i[ backups backups_unread ]).first ] } }
    default, his = Backup::Folder.default.path, @home.realpath.join("copias").tap(&:mkpath)
    choose = ->(folder) { Preference.current.update!(export_defaults: { "backup" => Backup::Settings::DEFAULTS.merge("folder" => folder&.to_s) }) }

    assert_equal [ false, nil ], said.call, "no copy at all"
    default.join("brain-backup-2026-12-13-030000").mkpath
    assert_equal [ true, nil ], said.call
    choose.(his)
    assert_equal [ true, nil ], said.call, "his is empty, and an old one is in the default one"
    his.join("brain-backup-2026-12-14-030000").mkpath
    assert_equal [ true, :backups ], said.call
    default.rmtree
    assert_equal [ false, :backups ], said.call
    his.rmtree
    assert_equal [ false, :backups_unread ], said.call, "a disk that is not plugged in"
    choose.(@data_dir.realpath.join("minhas").tap { it.join("brain-backup-2026-12-14-030000").mkpath })
    assert_equal [ true, nil ], said.call, "his, inside the data"
  end

  # A cut anywhere before the ticket leaves a Brain with his data, where he asks again; never his data gone and the texts forgotten.
  test "a cut before the ticket starts nothing, and a second press finishes" do
    serve
    connect_agent
    asked = { items: Uninstall::ITEMS, delete_data: true, confirmation: @data_dir.basename.to_s }
    @docker.before = ->(argv) { raise Interrupt if argv.first(2) == %w[ volume rm ] }
    assert_raises(Interrupt) { acting_as(:owner) { Uninstall.new(**asked).save } }
    assert_equal [ [], false, FakeDocker::FIRST ], [ @spawned, ticket?, @docker.volumes ]

    @docker.before = nil
    again = Uninstall.new(**asked)
    assert_equal :ours, again.memory
    assert acting_as(:owner) { again.save }, again.errors.full_messages.to_sentence
    assert_equal [ 1, [], [] ], [ @spawned.size, @docker.volumes, again.left ]
  end

  test "goes on when something stays, and writes it down where the uninstall does not reach" do
    serve
    connect_agent
    File.write(File.join(@harness_machine.root, ".claude.json"), "{ cortado")
    @docker.before = ->(argv) { @docker.off = true if argv.first == "stop" }
    uninstall = Uninstall.new(items: Uninstall::ITEMS, delete_data: true, confirmation: @data_dir.basename.to_s)

    assert acting_as(:owner) { uninstall.save }

    assert_equal [ 1, %i[ agent_file server volumes ] ], [ @spawned.size, uninstall.left.map(&:key) ]
    note = Pathname(uninstall.note)
    assert_equal [ Uninstall.launcher.call.logs_dir, 0o600 ], [ note.dirname, note.stat.mode & 0o777 ]
    uninstall.left.each { assert_includes note.read, "- #{it}" }

    note.dirname.rmtree
    note.dirname.write("um arquivo no lugar da pasta")
    uninstall = Uninstall.new(items: Uninstall::ITEMS, delete_data: true, confirmation: @data_dir.basename.to_s)
    assert acting_as(:owner) { uninstall.save }
    assert_nil uninstall.note
    assert_equal 2, @spawned.size
  end

  test "asks for the service with the memory, for the memory with the data, and for nothing of a folder that is not Brain's" do
    serve
    connect_agent
    name = @data_dir.basename.to_s
    refused = ->(**asked) { Uninstall.new(**asked).then { |uninstall| assert_not acting_as(:owner) { uninstall.save }; uninstall.errors.full_messages.sole } }

    assert_match(/remova também o serviço: um Brain que continua no ar/, refused.(items: %w[ memory ]))
    assert_match(/marque também o servidor de memória/, refused.(items: %w[ service ], delete_data: true, confirmation: name))
    assert_match(/use Configurações › Agentes/, refused.(items: %w[ agents ]))
    Memory::Runtime.new.lock.hold { assert_match(/Um trabalho está mexendo/, refused.(items: %w[ service memory ])) }
    @data_dir.join("master.key").delete
    assert_match(/não a apaga/, refused.(items: %w[ service memory ], delete_data: true, confirmation: name))
    assert_equal [ 1, [], true ], [ @docker.containers.size, @spawned, harnesses(:claude_code).reload.connected? ]
  end

  test "asks Docker nothing where no Brain was installed, and stops no server of memory that he left" do
    serve
    Uninstall.availability = -> { false }
    assert_not_includes Uninstall.new.offered, "memory"
    assert_empty @machine.calls

    Uninstall.availability = -> { true }
    assert acting_as(:owner) { Uninstall.new(items: %w[ service icon ]).save }
    assert_equal 1, @docker.containers.size
  end

  test "is irreversible, with its reason" do
    acting_as(:owner) { Uninstall.new(items: %w[ icon ]).save }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Event.find_by!(action: "uninstall_started").undo } }
    assert_includes error.message, "os dados apagados só voltam de um backup"
  end

  private
    def serve
      Memory::Runtime::State.new(@data_dir).update(image: Memory::Runtime::Compose::PINNED_IMAGE, port: 8890)
      Memory::Document.create!(bank: "memory", document_id: "SRC-0901", signature: "assinatura-demo", state: "stored", stored_at: Time.current)
      @docker.serve(@data_dir)
    end

    def ticket? = @data_dir.join("tmp/uninstall-ticket.json").exist?
    def ticket = JSON.parse(@data_dir.join("tmp/uninstall-ticket.json").read)
end

require "test_helper"
require_relative "../../../support/login_service"

# What the file says × what the system says × whose the service is × what is asked of it (P8-04f):
# the commands each meeting sends, and that none of them writes the login state of a service that is not this Brain's. The
# other rows are the page's (SetupLoginMatrixTest), Saúde's (Health::MachineTest) and the installer's (InstallerTest).
class Brain::Launcher::LoginMatrixTest < ActiveSupport::TestCase
  setup { @root = Pathname(Dir.mktmpdir("brain-matrix-")) }
  teardown { FileUtils.rm_rf(@root) }

  %w[ darwin24 linux-gnu ].each do |os|
    %i[ start restart stop ].each do |act|
      test "#{act} on #{os} sends only what each meeting of the file, the system and the service allows" do
        [ false, true ].each do |loaded|
          LoginService.each_cell(@root.join(loaded.to_s), os) do |fake, file, system, service, cell|
            fake.loaded = loaded && system != :absent && service != :none
            fake.write_release
            before = fake.opens_at_login

            answered = fake.service.public_send(act)

            acts, detached = expected(act, os, file, system, service, fake_loaded: loaded)
            assert_equal acts, fake.acts, cell
            assert_equal detached ? 1 : 0, fake.runner.spawned.size, "#{cell}: started with no service"
            assert_equal !(act != :start && service == :unreadable && system != :absent), answered, "#{cell}: its answer"
            assert_equal before, fake.opens_at_login, "#{cell}: another's login state changed" unless service == :ours
            next unless service == :ours && os == "darwin24" && system != :absent && act != :stop

            assert_equal !stays_off?(file, system), fake.opens_at_login, "#{cell}: the next login"
            assert fake.loaded, "#{cell}: the icon could not open Brain"
          end
        end
      end
    end
  end

  # A service that is loaded with its file gone names no folder: it is started and stopped as before, its login state is
  # never written, and the log does not say that the system refused what nobody asked of it.
  test "starts and stops a loaded service with no file, and never writes its login state" do
    fake = LoginService.new(@root, file: :off, service: :none)
    fake.loaded = true
    fake.instance.log_file.dirname.mkpath
    assert fake.service.start
    assert fake.service.restart
    assert fake.service.stop
    assert_equal [ "kickstart", "kickstart -k", "bootout" ], fake.acts
    assert_not fake.instance.log_file.exist?
  end

  # The one place that writes a login state asks whose it is by itself, whoever calls it.
  test "writes the login state of its own service alone" do
    %w[ darwin24 linux-gnu ].product(LoginService::SERVICES, [ true, false ]).each do |os, whose, on|
      fake = LoginService.new(@root.join("#{os}-#{whose}-#{on}"), os:, service: whose)
      written = fake.service.open_at_login(on)
      assert_equal whose == :ours ? [ true, [ on ? "enable" : "disable" ] ] : [ false, [] ], [ written, fake.acts ], "#{os}: #{whose}"
    end
  end

  # Neither the file nor the system says how it was: a start changes nothing about login, and guesses nothing.
  test "leaves the login as it is when neither the file nor the system says how it is to be" do
    %w[ darwin24 linux-gnu ].product([ true, false ], %i[ start restart ]).each do |os, opens, act|
      fake = LoginService.new(@root.join("#{os}-#{opens}-#{act}"), os:, file: :unreadable, system: opens ? :on : :off)
      fake.silent = true
      fake.service.public_send(act)
      assert_equal [ opens, [] ], [ fake.opens_at_login, fake.changes ], "#{os}: #{act}, login #{opens ? "on" : "off"}"
    end
  end

  # The command failed or answered late, and did it all the same.
  test "takes a change whose answer was lost for what the system then says" do
    %w[ darwin24 linux-gnu ].product([ true, false ]).each do |os, on|
      fake = LoginService.new(@root.join("#{os}-#{on}"), os:, file: on ? :off : :on, system: on ? :off : :on)
      fake.loses_answers = true
      assert fake.login_start.change(on), "#{os}: #{on}"
      assert_equal [ on, on ? :on : :off ], [ fake.opens_at_login, fake.instance.login_choice ]
      fake.service.start
      assert_equal on, fake.opens_at_login, "#{os}: the next start changed his choice"
    end
  end

  test "writes down that the system refused to keep Brain from opening at login after a start" do
    fake = LoginService.new(@root, file: :off)
    fake.refuses = true
    fake.instance.log_file.dirname.mkpath
    assert fake.service.start
    assert_match(/refused to keep Brain from opening at login$/, fake.instance.log_file.read)
  end

  private
    # The acts, and whether Brain starts by itself, with no service.
    def expected(act, os, file, system, service, fake_loaded:)
      return [ [], act != :stop ] if system == :absent || service.in?(%i[ other none ])
      return [ [], act == :start ] if service == :unreadable
      return [ [ *("daemon-reload" unless act == :stop), act.to_s ], false ] if os == "linux-gnu"
      return [ fake_loaded ? [ "bootout" ] : [], false ] if act == :stop

      up = fake_loaded ? { start: %w[ kickstart ], restart: %w[ bootout bootstrap ] }.fetch(act) : %w[ bootstrap ]
      [ [ "enable", *up, *("disable" if stays_off?(file, system)) ], false ]
    end

    # His choice, or how the system has it when that cannot be read.
    def stays_off?(file, system) = file == :off || (file == :unreadable && system == :off)
end

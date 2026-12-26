require "test_helper"
require_relative "../../../support/login_service"

# Each data folder's login service has a name of its own (#383): what the launcher reads of it, before the installer gave one,
# with one, and halfway. What the installer writes is InstallerTest's.
class Brain::Launcher::ServiceNameTest < ActiveSupport::TestCase
  DEFAULT = "app.brain3.default"
  OWN = "app.brain3.0f1e2d3c4b5a"

  setup { @root = Pathname(Dir.mktmpdir("brain-name-")) }
  teardown { FileUtils.rm_rf(@root) }

  # What the installer recorded × whose the two files are. A Brain that was only updated has a file of the default name and
  # nothing recorded; an install cut before it wrote the new file has a name recorded and the old file.
  test "goes by the name whose file is this folder's, then by the one recorded, then by the default" do
    { [ nil, :ours, :none ] => [ DEFAULT, :ours ], [ nil, :none, :none ] => [ DEFAULT, :none ], [ nil, :other, :none ] => [ DEFAULT, :other ],
      [ nil, :unreadable, :none ] => [ DEFAULT, :unreadable ], [ OWN, :none, :ours ] => [ OWN, :ours ], [ OWN, :other, :ours ] => [ OWN, :ours ],
      [ OWN, :ours, :none ] => [ DEFAULT, :ours ], [ OWN, :other, :none ] => [ OWN, :none ], [ OWN, :unreadable, :unreadable ] => [ OWN, :unreadable ],
      [ OWN, :none, :other ] => [ OWN, :other ] }.each_with_index do |((recorded, default, own), expected), at|
      systems do |os|
        fake = brain(at, os:, recorded:, default:, own:)
        assert_equal expected, [ fake.instance.label, fake.instance.login_service ], [ os, recorded, default, own ].join(" · ")
      end
    end
  end

  test "takes no name from the record but one the installer writes" do
    [ "app.brain3.../../x", "app.brain3.", "outro.programa", "app.brain3.A b", "" ].each_with_index do |text, at|
      assert_equal DEFAULT, brain("x#{at}", recorded: text, default: :none).instance.label, text
    end
  end

  test "stops, starts, restarts and keeps from login its own service, and leaves the default one, another folder's, alone" do
    systems do |os|
      fake = brain("proprio", os:, recorded: OWN, default: :other, own: :ours)
      fake.loaded = true
      service = fake.service
      assert service.restart && service.stop && service.start
      assert fake.login_start.change(false)
      assert_not fake.login_start.on?, os

      asked = managed(fake)
      assert_includes asked, OWN, os
      assert_not_includes asked, DEFAULT, os
    end
  end

  test "uninstalls its own service, or the one of the default name that is still its own, and nothing of another folder's" do
    systems do |os|
      { "novo" => [ OWN, :other, :ours, OWN ], "antigo" => [ nil, :ours, :other, DEFAULT ], "cortado" => [ OWN, :ours, :none, DEFAULT ] }.each do |name, (recorded, default, own, gone)|
        fake = brain(name, os:, recorded:, default:, own:)
        kept = files(fake).reject { it.basename.to_s.include?(gone) }

        assert_equal %w[ service ], uninstaller(fake).call(items: %w[ service ])
        assert_equal kept, files(fake), "#{os}: #{name}"
        assert_equal [ gone ], managed(fake).uniq, "#{os}: #{name}"
      end
    end
  end

  # An installer saved from before the names writes the default file again beside the folder's own.
  test "uninstalls every service that names this folder, and none that names another or cannot be read" do
    systems do |os|
      fake = brain("dois", os:, recorded: nil, default: :ours, own: :ours)
      fake.write_service(:other, name: "app.brain3.aaaaaaaaaaaa")
      fake.write_service(:unreadable, name: "app.brain3.bbbbbbbbbbbb")
      kept = files(fake).select { it.to_s.match?(/a{12}|b{12}/) }

      assert_equal %w[ service ], uninstaller(fake).call(items: %w[ service ])
      assert_equal kept, files(fake), os
      assert_equal [ OWN, DEFAULT ].sort, managed(fake).uniq.sort, os
      assert_equal 2, fake.runner.argv_text.scan(/bootout|--user stop/).size, "#{os}: each is stopped"
    end
  end

  test "finds the folder's own service with the record of its name gone" do
    systems do |os|
      fake = brain("sem-registro", os:, recorded: nil, default: :other, own: :ours)
      assert_equal [ OWN, :ours ], [ fake.instance.label, fake.instance.login_service ], os

      uninstaller(fake).call(items: %w[ service ])
      assert_equal [ DEFAULT ], files(fake).map { it.basename.to_s.delete_suffix(it.extname) }, os
    end
  end

  # Loaded, with no file, under the name every folder had: this Brain's or another's. Stopped by its pid, launchd would bring
  # this one back under an update; booted out, another's Brain would stop.
  test "touches no service of the default name that is loaded with its file gone, and refuses what would need it stopped" do
    systems do |os|
      fake = brain("sem-arquivo", os:, recorded: nil, default: :none)
      fake.write_release
      fake.loaded = true

      assert fake.service.unreadable?, os
      assert_equal [ false, false ], [ fake.service.stop, fake.service.restart ], os
      assert_raises(Brain::Launcher::Uninstaller::Error) { uninstaller(fake).call(items: %w[ service ]) }
      assert_empty fake.acts, os
      assert fake.service.start
      assert_equal 1, fake.runner.spawned.size, "#{os}: the icon opens Brain with no service"

      fake.loaded = false
      assert fake.service.stop, "#{os}: with nothing loaded there is nothing to tell apart"
    end
  end

  test "asks nothing of the service manager for a folder no installer has been in, and never the service another folder has" do
    systems do |os|
      fake = LoginService.new(@root.join("#{os}-novo"), os:, service: :none, data_dir: "minha")
      fake.loaded = true

      assert_equal [ false, true, false ], [ fake.service.unreadable?, fake.service.stop, fake.service.restart ], os
      assert_empty fake.runner.calls, os
    end
  end

  private
    def systems(&) = %w[ darwin24 linux-gnu ].each(&)

    # A Brain outside the standard data folder, with the files of the two names each naming this folder, another, or nothing.
    def brain(name, os: "darwin24", recorded: nil, default: :none, own: :none)
      LoginService.new(@root.join("#{os}-#{name}"), os:, service: :none, data_dir: "minha").tap do |fake|
        fake.instance.service_env_path.write([ "PORT=8792", ("BRAIN_SERVICE=#{recorded}" if recorded) ].compact.join("\n") + "\n", perm: 0o600)
        fake.write_service(default, name: DEFAULT)
        fake.write_service(own, name: OWN)
      end
    end

    def files(fake) = fake.instance.home.glob("{Library/LaunchAgents,.config/systemd/user}/*").sort

    # The names of the services asked of the service manager.
    def managed(fake) = fake.runner.argv_text.scan(/app\.brain3\.[a-z0-9]+/)

    def uninstaller(fake) = Brain::Launcher::Uninstaller.new(fake.instance, runner: fake.runner)
end

require "test_helper"

# Where the icon and the CLI find the installed Brain (spec/08 §2): the folders script/install uses, and the port it
# recorded, which may be other than 8790 (B-10).
class Brain::Launcher::InstanceTest < ActiveSupport::TestCase
  setup { @home = Pathname(Dir.mktmpdir("brain-instance-")) }
  teardown { FileUtils.rm_rf(@home) }

  test "uses the installer's folders on macOS, Linux and WSL2" do
    mac = instance(host_os: "darwin24")
    assert_equal [ :macos, @home.join("Library/Application Support/Brain"), @home.join(".local/share/brain-app") ], [ mac.os, mac.data_dir, mac.app_dir ]

    linux = instance(env: { "XDG_DATA_HOME" => @home.join("xdg").to_s })
    assert_equal [ :linux, @home.join("xdg/brain"), @home.join("xdg/brain-app") ], [ linux.os, linux.data_dir, linux.app_dir ]

    assert_equal :wsl, instance(env: { "WSL_DISTRO_NAME" => "Ubuntu" }).os
    assert_equal :wsl, instance(kernel_release: "6.6.87-microsoft-standard-WSL2").os
  end

  test "keeps the installer's logs where the installer writes them, outside the data and the app" do
    assert_equal @home.join("Library/Logs/Brain"), instance(host_os: "darwin24").logs_dir
    assert_equal @home.join(".local/state/brain"), instance.logs_dir
    assert_equal @home.join("estado/brain"), instance(env: { "XDG_STATE_HOME" => @home.join("estado").to_s, "WSL_DISTRO_NAME" => "Ubuntu" }).logs_dir
  end

  test "looks for its icon in the system's apps too, only for who has this home, and a folder and a link to it are one" do
    assert_equal [ @home.join("Applications"), @home.join("System/Applications") ], instance(host_os: "darwin24").app_folders
    his = Brain::Launcher::Instance.new(env: {}, home: Etc.getpwuid.dir, host_os: "darwin24", kernel_release: "")
    assert_equal Pathname("/Applications"), his.system_apps

    @home.join("System/Applications").mkpath
    @home.join("Applications").make_symlink(@home.join("System/Applications"))
    assert_equal [ @home.join("Applications") ], instance(host_os: "darwin24").app_folders
  end

  test "his desktop on Linux is where the system says, and where it is when nothing says" do
    assert_equal [ @home.join("Desktop") ], instance.desktop_folders
    said = @home.join(".config").tap(&:mkpath).join("user-dirs.dirs")
    said.write(%(#XDG_DESKTOP_DIR="$HOME/Antiga"\nXDG_DESKTOP_DIR="$HOME/Área de Trabalho"\n))
    assert_equal [ @home.join("Área de Trabalho"), @home.join("Desktop") ], instance.desktop_folders
    said.write(%(XDG_DESKTOP_DIR="/mnt/mesa"\n))
    assert_equal Pathname("/mnt/mesa"), instance.desktop_folders.first
    said.write(%(XDG_DESKTOP_DIR="$HOME/Desktop"\n))
    assert_equal [ @home.join("Desktop") ], instance.desktop_folders
  end

  test "follows BRAIN_DATA_DIR and BRAIN_APP_DIR, as the command the installer writes sets them" do
    moved = instance(env: { "BRAIN_DATA_DIR" => "/dados", "BRAIN_APP_DIR" => "/app" })

    assert_equal [ Pathname("/dados"), Pathname("/app/current") ], [ moved.data_dir, moved.current_dir ]
    assert_equal Pathname("/dados/launch-code"), moved.launch_code_path
  end

  test "reads the port the installer recorded, and falls back to 8790 when there is none or it is not a port" do
    data = @home.join(".local/share/brain").tap(&:mkpath)
    assert_equal "http://127.0.0.1:8790", instance.base_url

    data.join("port").write("8793\n")
    assert_equal 8793, instance.port
    assert_equal "http://127.0.0.1:8793", instance.base_url

    [ "", "abc", "0", "99999", "8790 8791", "-1" ].each do |junk|
      data.join("port").write(junk)
      assert_equal 8790, instance.port, junk.inspect
    end
  end

  test "names Brain 3's own command, service and icon, never Brain 2's (B-10)" do
    assert_equal @home.join(".local/bin/brain3"), instance.command_path
    assert_equal "app.brain3.default", Brain::Launcher::Instance::LABEL
    assert_equal "Brain 3", instance.name
  end

  test "after the switch goes by Brain, and tells him to type brain only when that is its own (B-10, P9-03c)" do
    switched = instance(env: { "BRAIN_DATA_DIR" => @home.join("dados").to_s })
    @home.join("dados/brain2-switch/0001").tap(&:mkpath).join("journal.json").write(%({"names_at":"x"}))
    short = @home.join(".local/bin").tap(&:mkpath).join("brain")
    assert_equal [ "Brain", "brain3", @home.join(".local/bin/brain3"), "app.brain3.default" ], [ switched.name, switched.typed_command, switched.command_path, switched.label ]

    short.write("#!/bin/sh\n# brain3-command: x\nBRAIN_DATA_DIR='#{@home.join("dados")}'\n")
    assert_equal [ "brain", "brain3" ], [ switched, instance(env: { "BRAIN_DATA_DIR" => @home.join("outros").to_s }) ].map(&:typed_command)
    @home.join("dados/brain2-switch/0001/journal.json").delete
    assert_equal [ "Brain 3", "brain3" ], [ switched.name, switched.typed_command ]
  end

  private
    def instance(env: {}, host_os: "linux-gnu", kernel_release: "6.8.0-49-generic")
      Brain::Launcher::Instance.new(env:, home: @home, host_os:, kernel_release:)
    end
end

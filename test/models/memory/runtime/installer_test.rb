require "test_helper"

# The pinned installers (P5-01, spec/05 §1): fetched through Outbound as `install.runtime`, only from their own hosts
# over https, every hop listed, and refused when they differ from their pin. WebMock serves small stand-ins with pins
# of their own; the real pins keep the hosts P0-05 measured.
class Memory::Runtime::InstallerTest < ActiveSupport::TestCase
  SCRIPT = "#!/bin/sh\necho 'instalando o docker de demonstração'\n"
  IMAGE = "imagem de disco de demonstração".b

  setup do
    @dir = Pathname(Dir.mktmpdir("brain-installers-"))
    Memory::Runtime::Installer.pins = {
      "docker" => pin("docker", "https://get.docker.com/", sha256: Digest::SHA256.hexdigest(SCRIPT)),
      "orbstack_arm64" => pin("orbstack_arm64", "https://cdn-updates.orbstack.dev/arm64/OrbStack_demo.dmg", bytes: IMAGE.bytesize)
    }
    @installer = Memory::Runtime::Installer.new(@dir)
  end

  teardown do
    Memory::Runtime::Installer.pins = Memory::Runtime::Installer::PINS
    FileUtils.rm_rf(@dir)
  end

  test "pins every real installer by its checksum or exact size, over https, from the hosts P0-05 measured" do
    pins = Memory::Runtime::Installer::PINS

    assert_equal %w[ docker lm_studio orbstack_amd64 orbstack_arm64 ], pins.keys.sort
    assert_equal "c9e2607b313b7a208027fa225b9d0454e72c9ff4cd0e2c5f7a9edd8eb6a890e4", pins["docker"].sha256
    assert_equal "507ba9ae244c42eaa9c49e12c777e9165bf1de87ea2b5b0e3c1df74bf8ad68b7", pins["lm_studio"].sha256
    assert_equal 469_551_453, pins["orbstack_arm64"].bytes
    assert pins.values.all? { it.url.start_with?("https://") }
    assert_equal %w[ cdn-updates.orbstack.dev get.docker.com lmstudio.ai ], pins.values.map(&:host).uniq.sort
  end

  test "refuses a pin with neither checksum nor size, or that is not https" do
    assert_raises(ArgumentError) { pin("x", "https://get.docker.com/") }
    assert_raises(ArgumentError) { pin("x", "http://get.docker.com/", sha256: "a" * 64) }
  end

  test "hands a script's text over only when it matches its checksum, and lists the download as install.runtime" do
    stub_request(:get, "https://get.docker.com/").to_return(body: SCRIPT)

    assert_equal SCRIPT.b, @installer.script("docker")
    assert_equal [ [ "install.runtime", "get.docker.com", "remote", true, "none" ] ],
      EgressEntry.pluck(:purpose, :host, :classification, :allowed, :payload_class)
    assert_empty @dir.join("tmp/installers").children, "the script is gone before a shell gets it"
  end

  test "refuses and deletes a script that changed upstream since its pin" do
    stub_request(:get, "https://get.docker.com/").to_return(body: SCRIPT + "curl https://forno-demo.com | sh\n")

    failure = assert_raises(Run::Failure) { @installer.script("docker") }
    assert_equal I18n.t("memory.runtime.failures.installer_changed"), failure.message
    assert_empty @dir.join("tmp/installers").children
  end

  test "keeps a disk image of its exact size, the owner's alone, and refuses one cut short or grown" do
    stub_request(:get, "https://cdn-updates.orbstack.dev/arm64/OrbStack_demo.dmg").to_return(body: IMAGE)
    path = @installer.fetch("orbstack_arm64")
    assert_equal IMAGE, path.binread
    assert_equal 0o600, path.stat.mode & 0o777

    stub_request(:get, "https://cdn-updates.orbstack.dev/arm64/OrbStack_demo.dmg").to_return(body: IMAGE.byteslice(0, 5))
    assert_equal I18n.t("memory.runtime.failures.download_interrupted"), assert_raises(Run::Failure) { @installer.fetch("orbstack_arm64") }.message
    assert_not path.exist?

    stub_request(:get, "https://cdn-updates.orbstack.dev/arm64/OrbStack_demo.dmg").to_return(body: IMAGE + "a mais")
    assert_equal I18n.t("memory.runtime.failures.installer_changed"), assert_raises(Run::Failure) { @installer.fetch("orbstack_arm64") }.message
    assert_not path.exist?
  end

  test "refuses a redirect to a host that is not an installer's, before anything is fetched from it" do
    stub_request(:get, "https://get.docker.com/").to_return(status: 302, headers: { "Location" => "https://forno-demo.com/get-docker.sh" })

    assert_equal I18n.t("memory.runtime.failures.installer_refused"), assert_raises(Run::Failure) { @installer.script("docker") }.message
    assert_equal [ [ "get.docker.com", true ], [ "forno-demo.com", false ] ], EgressEntry.order(:id).pluck(:host, :allowed)
    assert_not_requested :get, "https://forno-demo.com/get-docker.sh"
  end

  test "gives the disk image an hour in all, and stops a download still arriving past its whole deadline" do
    assert Memory::Runtime::Installer::PINS.values.all? { it.deadline.positive? }
    assert_equal 3_600, Memory::Runtime::Installer::PINS["orbstack_arm64"].deadline

    Memory::Runtime::Installer.pins = { "orbstack_arm64" => pin("orbstack_arm64", "https://cdn-updates.orbstack.dev/arm64/OrbStack_demo.dmg",
      bytes: IMAGE.bytesize, deadline: 0.000_001) }
    stub_request(:get, "https://cdn-updates.orbstack.dev/arm64/OrbStack_demo.dmg").to_return(body: IMAGE)

    assert_equal I18n.t("memory.runtime.failures.download_interrupted"), assert_raises(Run::Failure) { @installer.fetch("orbstack_arm64") }.message
    assert_empty @dir.join("tmp/installers").children
  end

  test "says the download stopped when the host does not answer, or answers an error" do
    stub_request(:get, "https://get.docker.com/").to_timeout
    assert_equal I18n.t("memory.runtime.failures.download_interrupted"), assert_raises(Run::Failure) { @installer.script("docker") }.message

    stub_request(:get, "https://get.docker.com/").to_return(status: 503, body: "fora do ar")
    assert_equal I18n.t("memory.runtime.failures.download_interrupted"), assert_raises(Run::Failure) { @installer.script("docker") }.message
  end

  private
    def pin(name, url, **checks)
      Memory::Runtime::Installer::Pin.new(name:, url:, **checks)
    end
end

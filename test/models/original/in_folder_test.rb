require "test_helper"

# "Mostrar na pasta" (O-08, spec/04 §4; Brain 2 #213, #218, #245): an original's file shown in its folder by the
# system's file manager, through one fixed command and no shell, and nothing else. A file gone from its folder, a link in
# its place and a file that runs are refused, and the file manager is never launched for them.
class Original::InFolderTest < ActiveSupport::TestCase
  include TaskTestHelper

  setup do
    @launched = []
    @launcher = Original::InFolder.launcher
    Original::InFolder.launcher = ->(command) { @launched << command }
  end

  teardown { Original::InFolder.launcher = @launcher }

  test "selects the file in Finder, in Explorer through WSL, and opens its folder on Linux" do
    original = capture("Ata da obra", filename: "ata.md", kind: "meetings", captured_at: Time.utc(2026, 12, 10, 13))
    path = File.join(ActiveStorage::Blob.service.root, "2026/12/meetings/ata.md")

    assert_equal [ "open", "-R", path ], in_folder(original, "apple_silicon").command
    assert_equal [ "open", "-R", path ], in_folder(original, "intel_mac").command
    assert_equal [ "xdg-open", File.dirname(path) ], in_folder(original, "linux").command

    with_distribution("Debian") do
      assert_equal [ "explorer.exe", "/select,\\\\wsl.localhost\\Debian#{path.tr("/", "\\")}" ], in_folder(original, "wsl2").command
    end
  end

  test "gives Explorer a Windows drive's own path" do
    in_folder = in_folder(originals(:reuniao_obra), "wsl2")
    in_folder.instance_variable_set(:@path, "/mnt/c/Brain/files/2026/12/meetings/ata da obra.md")

    assert_equal [ "explorer.exe", "/select,C:\\Brain\\files\\2026\\12\\meetings\\ata da obra.md" ], in_folder.command
  end

  test "launches the file manager once, with the file's path as one argument whatever its name" do
    original = capture("Ata", filename: "ata; rm -rf ~ $(touch x) `y`.md")

    Brain::Platform.as("apple_silicon") { Original::InFolder.new(original).reveal }

    assert_equal 1, @launched.size
    assert_equal 3, @launched.first.size
    assert_equal Original::InFolder.new(original).path, @launched.first.last
    assert File.exist?(@launched.first.last)
  end

  test "says the file is missing when it was renamed or moved by hand, and launches nothing" do
    original = capture("Receita do pão de mel", filename: "pao-de-mel.md")
    in_folder = Original::InFolder.new(original)
    assert_nil in_folder.refusal

    File.rename(in_folder.path, "#{in_folder.path}.bak")

    assert in_folder.missing?
    assert_equal :missing, in_folder.refusal
    assert_includes Original.missing_files, original
    error = assert_raises(Brain::Error::Validation) { in_folder.reveal }
    assert_equal "O arquivo de #{original.code} não está mais na pasta: foi renomeado ou movido à mão. Devolva-o ao lugar, com o mesmo nome.",
      error.message
    assert_empty @launched
  end

  test "does not follow a link left in the file's place" do
    original = capture("Planta", filename: "planta.md")
    in_folder = Original::InFolder.new(original)
    outside = Rails.root.join("tmp", "fora-#{Process.pid}.md").tap { File.write(it, "fora") }
    File.delete(in_folder.path)
    File.symlink(outside, in_folder.path)

    assert_equal :missing, in_folder.refusal
    assert_raises(Brain::Error::Validation) { in_folder.reveal }
    assert_empty @launched
  ensure
    FileUtils.rm_f(outside) if outside
  end

  test "refuses to open a file that runs, by its name or its mode" do
    %w[ instalar.command setup.sh Brain.app atalho.desktop programa.exe macro.ps1 ajuda.chm site.webloc inicio.jnlp
        pasta.scf app.appref-ms painel.settingcontent-ms correcao.msp ].each do |filename|
      original = capture("conteúdo de #{filename}", filename:)

      assert_equal :executable, Original::InFolder.new(original).refusal, filename
      error = assert_raises(Brain::Error::Validation, filename) { Original::InFolder.new(original).reveal }
      assert_match(/\A#{original.code} é um arquivo que roda .* o Brain não o entrega ao sistema/, error.message)
    end

    runnable = capture("#!/bin/sh\necho oi", filename: "leia-me")
    File.chmod(0o755, Original::InFolder.new(runnable).path)
    assert_equal :executable, Original::InFolder.new(runnable).refusal

    assert_empty @launched
  end

  test "reads a file on a Windows drive under WSL by its name alone, since every file there has the executable bit" do
    original = capture("Ata da obra", filename: "ata.md")
    program = capture("MZ", filename: "programa.exe")
    File.chmod(0o755, Original::InFolder.new(original).path)

    assert_equal :executable, in_folder(original, "wsl2").refusal, "off the drive, the mode still tells"

    on_drive = in_folder(original, "wsl2").tap { it.define_singleton_method(:drvfs?) { true } }
    assert_not on_drive.executable?
    assert_nil on_drive.refusal
    assert_equal :executable, in_folder(program, "wsl2").tap { it.define_singleton_method(:drvfs?) { true } }.refusal

    assert drive_path(in_folder(original, "wsl2"), "/mnt/c/Brain/files/2026/12/meetings/ata.md").drvfs?
    assert_not drive_path(in_folder(original, "wsl2"), "/home/voce/Brain/files/ata.md").drvfs?
    assert_not drive_path(in_folder(original, "linux"), "/mnt/c/Brain/files/ata.md").drvfs?
  end

  test "looks for Windows' opener where the login service's PATH has none, and a demo's stays without" do
    said = Pathname(Dir.mktmpdir("brain-opener")).join("path")
    opened = ->(inside) do
      Rails.configuration.x.demo = inside
      @launcher.call([ "/bin/sh", "-c", 'printf %s "$PATH" > "$0"', said.to_s ]).join
      said.read
    end
    assert_equal "#{ENV["PATH"]}:/mnt/c/Windows", opened.call(false)
    assert_equal ENV["PATH"], opened.call(true)
  ensure
    Rails.configuration.x.demo = false
    said&.dirname&.rmtree
  end

  test "says so in words when the system has no file manager to launch" do
    Original::InFolder.launcher = ->(_command) { raise Errno::ENOENT, "xdg-open" }

    error = assert_raises(Brain::Error::Validation) { Original::InFolder.new(originals(:reuniao_obra)).reveal }
    assert_equal "Não deu para abrir a pasta de SRC-0901 neste computador.", error.message
  end

  private
    def capture(content, filename:, **options)
      acting_as(:owner) { Original.capture(io: StringIO.new(content), filename:, **options) }
    end

    def in_folder(original, kind)
      Original::InFolder.new(original, platform: Brain::Platform.new(kind))
    end

    def drive_path(in_folder, path)
      in_folder.tap { it.instance_variable_set(:@path, path) }
    end

    def with_distribution(name)
      previous = ENV["WSL_DISTRO_NAME"]
      ENV["WSL_DISTRO_NAME"] = name
      yield
    ensure
      ENV["WSL_DISTRO_NAME"] = previous
    end
end

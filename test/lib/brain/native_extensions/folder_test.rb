require "test_helper"

# The one folder native code loads from (N-06, spec/11 §8), judged by lstat before any of its code runs: no link out of
# it, no `..`, nothing another user can change, and no new gems.
class Brain::NativeExtensions::FolderTest < ActiveSupport::TestCase
  include NativeFixtures

  test "finds a sound extension, and nothing at all when the folder is not there" do
    assert_empty folder.extensions
    assert_nil folder.problem

    place_native("forno_painel")

    assert_equal [ [ "forno_painel", nil ] ], folder.extensions.map { [ it.name, it.problem ] }
    assert folder.find("forno_painel").ok?
  end

  test "refuses a link anywhere: as the extension, inside it, or as the folder itself, even one that points inside" do
    outside = Pathname(Dir.mktmpdir("brain-outside-"))
    FileUtils.cp_r(NativeFixtures::FIXTURES.join("forno_painel"), outside.join("forno_painel"))
    native_root.mkpath
    File.symlink(outside.join("forno_painel"), native_root.join("forno_link"))
    dir = place_native("forno_painel")
    File.symlink(outside.join("forno_painel/lib/forno_painel/engine.rb"), dir.join("lib/forno_painel/other.rb"))
    inner = place_native("forno_painel", as: "forno_dentro")
    File.symlink(inner.join("extension.yml"), inner.join("copy.yml"))

    assert_equal({ "forno_dentro" => "link", "forno_link" => "link", "forno_painel" => "link" }, folder.extensions.to_h { [ it.name, it.problem ] })

    FileUtils.rm_rf(native_root)
    File.symlink(outside, native_root)
    assert_equal "root_link", folder.problem
    assert_empty folder.extensions
    assert_equal "root_link", folder.find("forno_painel").problem
  ensure
    FileUtils.rm_rf(outside) if outside
  end

  test "never walks out by name: `..`, a slash, capitals, accents or a line break are no extension's name" do
    place_native("forno_painel")

    [ "..", "../forno_painel", "forno/painel", "Forno", "forno_pão", "forno\u2028painel", "forno\npainel", "f", "" ].each do |name|
      assert_nil folder.find(name), name.inspect
    end
    native_root.join("Forno-Velho").mkpath
    assert_equal "name", folder.extensions.find { it.name == "Forno-Velho" }.problem
  end

  test "refuses what another user could change: a file or a folder writable by a shared group or the world" do
    dir = place_native("forno_painel")
    dir.join("extension.yml").chmod(0o664)
    assert_equal "foreign", folder.find("forno_painel").problem

    dir.join("extension.yml").chmod(0o644)
    dir.join("lib").chmod(0o777)
    assert_equal "foreign", folder.find("forno_painel").problem

    dir.join("lib").chmod(0o755)
    native_root.chmod(0o777)
    assert_equal "root_foreign", folder.problem
  ensure
    native_root.chmod(0o755) if native_root.exist?
  end

  test "lets the group write only when it is the user's own private group, as Linux's umask 002 leaves an agent's files" do
    dir = place_native("forno_painel")
    dir.join("extension.yml").chmod(0o664)
    own_group = dir.join("extension.yml").stat.gid

    assert Brain::NativeExtensions::Folder.new(native_root, private_gid: own_group).find("forno_painel").ok?
    assert_equal "foreign", Brain::NativeExtensions::Folder.new(native_root, private_gid: nil).find("forno_painel").problem, "a shared group, as macOS's staff"
    assert_equal "foreign", Brain::NativeExtensions::Folder.new(native_root, private_gid: own_group + 1).find("forno_painel").problem

    dir.join("extension.yml").chmod(0o666)
    assert_equal "foreign", Brain::NativeExtensions::Folder.new(native_root, private_gid: own_group).find("forno_painel").problem, "the world never writes"
  end

  test "refuses a folder owned by another user, and everything in it" do
    place_native("forno_painel")
    other = Brain::NativeExtensions::Folder.new(native_root, uid: Process.uid + 1)

    assert_equal "root_foreign", other.problem
    assert_equal "root_foreign", other.find("forno_painel").problem
    assert_empty other.extensions
  end

  test "refuses new gems: a Gemfile, a gemspec, gems.rb, or Ruby that inlines or installs a gem" do
    { "Gemfile" => "source 'x'", "forno.gemspec" => "", "gems.rb" => "", "Gemfile.lock" => "" }.each do |file, body|
      dir = place_native("forno_painel")
      dir.join(file).write(body)
      assert_equal "gems", folder.find("forno_painel").problem, file
      FileUtils.rm_rf(dir)
    end

    [ "require \"bundler/inline\"", "Gem.install(\"x\")", "Gem::Installer.at(path)", "gemfile do\n  gem 'x'\nend" ].each do |code|
      dir = place_native("forno_painel")
      dir.join("lib/forno_painel/extra.rb").write(code)
      assert_equal "gems", folder.find("forno_painel").problem, code
      FileUtils.rm_rf(dir)
    end
  end

  test "refuses a device, a pipe or a socket, a tree too large, and one without its manifest or its engine" do
    dir = place_native("forno_painel")
    File.mkfifo(dir.join("pipe").to_s)
    assert_equal "special", folder.find("forno_painel").problem
    dir.join("pipe").delete

    dir.join("extension.yml").delete
    assert_equal "manifest_missing", folder.find("forno_painel").problem
    FileUtils.rm_rf(dir)

    dir = place_native("forno_painel")
    dir.join("lib/forno_painel/engine.rb").delete
    assert_equal "engine_missing", folder.find("forno_painel").problem

    stub_const(Brain::NativeExtensions::Folder, :MAX_ENTRIES, 3) { assert_equal "too_large", folder.find("forno_painel").problem }
  end

  test "names extensions as the manifest does" do
    assert_equal Brain::Extensions::Manifest::NAME, Brain::NativeExtensions::NAME
  end

  private
    def folder = Brain::NativeExtensions::Folder.new(native_root, private_gid: nil)

    def stub_const(owner, name, value)
      old = owner.const_get(name)
      owner.send(:remove_const, name)
      owner.const_set(name, value)
      yield
    ensure
      owner.send(:remove_const, name)
      owner.const_set(name, old)
    end
end

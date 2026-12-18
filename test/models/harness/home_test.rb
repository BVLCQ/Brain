require "test_helper"

# The owner's home as Brain writes an agent's files in it: always the one it is given, and nothing outside it.
class Harness::HomeTest < ActiveSupport::TestCase
  setup do
    @dir = File.realpath(Dir.mktmpdir("brain-home"))
    @outside = File.realpath(Dir.mktmpdir("brain-home-outside"))
    @home = Harness::Home.new(@dir)
  end

  teardown { FileUtils.rm_rf([ @dir, @outside ]) }

  test "refuses a home that is not a folder, and never falls back to the process's own" do
    [ nil, "", File.join(@dir, "nao-existe") ].each do |path|
      assert_equal :home, assert_raises(Harness::Refused) { Harness::Home.new(path) }.reason
    end
    assert_raises(ArgumentError) { Harness::Agent.fetch("codex").registration }
  end

  test "writes only under the home, never through a dot-dot or into the home's parent" do
    [ File.join(@outside, "x.json"), File.join(@dir, "../x.json"), File.join(@dir, "a/./x.json"), File.join(@dir, "a/../../x.json") ].each do |path|
      assert_equal :outside_home, assert_raises(Harness::Refused, path) { @home.write(path, "{}", was: nil) }.reason, path
    end
    assert_empty Dir.children(@outside)
  end

  test "writes a new file 0600 in 0700 folders, keeps an existing file's mode, and leaves no temporary file" do
    path = File.join(@dir, ".codex/config.toml")
    @home.write(path, "a = 1\n", was: nil)
    assert_equal 0o600, File.stat(path).mode & 0o777
    assert_equal 0o700, File.stat(File.dirname(path)).mode & 0o777

    File.chmod(0o640, path)
    @home.write(path, "a = 2\n", was: "a = 1\n")
    assert_equal [ "a = 2\n", 0o640 ], [ File.read(path), File.stat(path).mode & 0o777 ]
    assert_equal [ "config.toml" ], Dir.children(File.dirname(path))
  end

  test "refuses to write over a file that is not what the caller read, or to create one that appeared meanwhile" do
    path = File.join(@dir, "mcp.json")
    File.write(path, "do agente")

    assert_equal :changed_meanwhile, assert_raises(Harness::Refused) { @home.write(path, "{}", was: nil) }.reason
    assert_equal :changed_meanwhile, assert_raises(Harness::Refused) { @home.delete(path, was: "outra coisa") }.reason
    assert_equal "do agente", File.read(path)
    assert_equal [ "mcp.json" ], Dir.children(@dir)
  end

  test "removes the one empty folder it is given, never a folder above it, a full one, a link or the home" do
    FileUtils.mkdir_p(File.join(@dir, ".config/brain/agents"))
    File.symlink(@outside, File.join(@dir, "atalho"))

    @home.delete_empty_folder(File.join(@dir, ".config/brain/agents"))
    assert_equal [ "brain" ], Dir.children(File.join(@dir, ".config")), "the empty folder above it stays"
    assert_empty Dir.children(File.join(@dir, ".config/brain"))

    @home.delete_empty_folder(File.join(@dir, ".config"))
    assert_equal :outside_home, assert_raises(Harness::Refused) { @home.delete_empty_folder(File.join(@dir, "atalho")) }.reason
    @home.delete_empty_folder(@dir)
    assert File.directory?(File.join(@dir, ".config/brain"))
    assert File.symlink?(File.join(@dir, "atalho"))
    assert File.directory?(@dir)
  end
end

require "test_helper"

# A connected agent's token, in a file only the owner reads, beside the CLI's config (spec/07 §6). Never in the agent's
# config.
class Harness::TokenFileTest < ActiveSupport::TestCase
  TOKEN = "tok-#{"a" * 40}".freeze

  setup do
    @dir = File.realpath(Dir.mktmpdir("brain-token-home"))
    @outside = File.realpath(Dir.mktmpdir("brain-token-outside"))
    @home = Harness::Home.new(@dir)
    @file = Harness::TokenFile.new(slug: "claude-code", home: @home)
  end

  teardown { FileUtils.rm_rf([ @dir, @outside ]) }

  test "writes the token 0600 in a 0700 folder beside the CLI's config, and replaces it on the next Conectar" do
    assert_equal :missing, @file.state

    @file.write(TOKEN)
    assert_equal File.join(@dir, ".config/brain/agents/claude-code.token"), @file.path
    assert_equal "#{TOKEN}\n", File.read(@file.path)
    assert_equal 0o600, File.stat(@file.path).mode & 0o777
    assert_equal 0o700, File.stat(File.dirname(@file.path)).mode & 0o777
    assert_equal :present, @file.state

    File.chmod(0o644, @file.path)
    assert_equal :open, @file.state, "the CLI refuses a token file others may read"
    @file.write("tok-#{"b" * 40}")
    assert_equal "tok-#{"b" * 40}\n", File.read(@file.path)
    assert_equal 0o600, File.stat(@file.path).mode & 0o777, "a token file is 0600 whatever it was"
  end

  test "closes Brain's own tokens folder to 0700 when it finds it open" do
    FileUtils.mkdir_p(File.join(@dir, ".config/brain/agents"))
    File.chmod(0o755, File.join(@dir, ".config/brain/agents"))

    @file.write(TOKEN)
    assert_equal 0o700, File.stat(File.join(@dir, ".config/brain/agents")).mode & 0o777
  end

  test "keeps the folders the owner already had when it removes the last token" do
    FileUtils.mkdir_p(File.join(@dir, ".config/brain"))
    @file.write(TOKEN)

    @file.remove
    assert_not File.exist?(File.join(@dir, ".config/brain/agents")), "Brain's own folder goes"
    assert File.directory?(File.join(@dir, ".config/brain")), "an empty folder above it stays"
  end

  test "keeps the CLI's own config, and its folder, when it removes the last token" do
    FileUtils.mkdir_p(File.join(@dir, ".config/brain"))
    File.write(File.join(@dir, ".config/brain/cli.json"), "{}")
    @file.write(TOKEN)
    Harness::TokenFile.new(slug: "hermes", home: @home).write(TOKEN)

    @file.remove
    assert_not File.exist?(@file.path)
    assert File.exist?(File.join(@dir, ".config/brain/agents/hermes.token")), "another agent's token stays"

    Harness::TokenFile.new(slug: "hermes", home: @home).remove
    assert_not File.exist?(File.join(@dir, ".config/brain/agents"))
    assert File.exist?(File.join(@dir, ".config/brain/cli.json"))
    @file.remove
  end

  test "refuses a token that is not one line of printable characters, and a slug that is not one" do
    [ "", "curto", "tok #{"a" * 40}", "tok-#{"a" * 40}\nmais", "tok-#{"a" * 40} ", "a" * 513 ].each do |token|
      assert_equal :token, assert_raises(Harness::Refused) { @file.write(token) }.reason
    end
    assert_not File.exist?(@file.path)

    [ "../claude", "Claude", "", "a" * 41, "claude/code" ].each do |slug|
      assert_raises(Harness::Refused) { Harness::TokenFile.new(slug:, home: @home) }
    end
  end

  test "refuses to write the token through a link, or into a folder that leads out of the home" do
    FileUtils.mkdir_p(File.join(@dir, ".config/brain/agents"))
    File.symlink(File.join(@outside, "roubado"), @file.path)
    assert_equal :link, assert_raises(Harness::Refused) { @file.write(TOKEN) }.reason
    assert_empty Dir.children(@outside)

    FileUtils.rm_rf(File.join(@dir, ".config"))
    File.symlink(@outside, File.join(@dir, ".config"))
    assert_equal :outside_home, assert_raises(Harness::Refused) { @file.write(TOKEN) }.reason
    assert_empty Dir.children(@outside)
  end
end

require "test_helper"

# The recall hook Conectar installs for Claude Code (P5-06, spec/05 §5, H-05, spec/07 §6 step 4): the script in Brain's own
# folder and the entry in the agent's settings.json, in a fake home of its own, never the machine's. Brain 2's
# test_recall_hook_perms.py cases: the entry is written where the agent reads its hooks, the rest of the file is kept,
# nothing is written over a file that does not read, and the token never goes into the agent's config.
class Harness::HookTest < ActiveSupport::TestCase
  URL = "http://127.0.0.1:3000".freeze

  setup do
    @dir = File.realpath(Dir.mktmpdir("brain-hook-home"))
    File.chmod(0o755, @dir)
    @home = Harness::Home.new(@dir)
    @harness = acting_as(:owner) { Harness.of("claude-code").tap(&:save!) }
    @hook = Harness::Hook.new(@harness, home: @home, url: URL)
  end

  teardown { FileUtils.rm_rf(@dir) }

  test "installs the script once in Brain's folder, 0700, and the entry in Claude Code's settings.json, keeping the rest" do
    seed ".claude/settings.json", JSON.pretty_generate(
      "model" => "opus", "permissions" => { "allow" => [ "Bash(git status)" ] },
      "hooks" => { "PreToolUse" => [ { "matcher" => "Bash", "hooks" => [ { "type" => "command", "command" => "echo oi" } ] } ] }
    ) + "\n", mode: 0o600

    assert_equal :missing, @hook.settings.state(@hook)
    assert_equal [ :written, :written ], @hook.install

    script = File.join(@dir, ".config/brain/hooks/recall.sh")
    assert_equal Harness::Hook::SCRIPT.binread, File.binread(script)
    assert_equal 0o700, File.stat(script).mode & 0o777
    assert_equal 0o700, File.stat(File.dirname(script)).mode & 0o777

    data = JSON.parse(File.read(settings_path))
    assert_equal [ "model", "permissions", "hooks" ], data.keys, "the rest of the document, in its order"
    assert_equal "opus", data["model"]
    assert_equal [ { "matcher" => "Bash", "hooks" => [ { "type" => "command", "command" => "echo oi" } ] } ], data["hooks"]["PreToolUse"], "the owner's own hook stays"
    entry = data.dig("hooks", "UserPromptSubmit", 0, "hooks", 0)
    assert_equal [ "command", Harness::Hook::TIMEOUT ], [ entry["type"], entry["timeout"] ]
    assert_includes entry["command"], "BRAIN_HOOK_URL=#{URL}"
    assert_includes entry["command"], token_path
    assert_includes entry["command"], script
    assert_equal entry, @hook.entry
    assert_equal 0o600, File.stat(settings_path).mode & 0o777, "the file keeps the mode it had"
    assert_equal :present, @hook.settings.state(@hook)
    assert_equal :present, @hook.script.state
    assert_equal [ :unchanged, :unchanged ], @hook.install, "a second Conectar writes nothing"
  end

  test "never writes the token into the agent's settings, and the script holds neither a secret nor an address" do
    token = "tok-#{"f" * 40}"
    Harness::TokenFile.new(slug: "claude-code", home: @home).write(token)
    @hook.install

    assert_no_match token, File.read(settings_path)
    assert_not_includes File.read(settings_path), "Bearer"
    assert_not_includes Harness::Hook::SCRIPT.read, "127.0.0.1"
    assert_not_includes Harness::Hook::SCRIPT.read, ".token"
  end

  test "is judged by the token file it names: another harness's entry coexists, and a changed one is written again" do
    other = acting_as(:owner) { Harness.create!(slug: "claude-code-trabalho", name: "Claude Code (trabalho)", agent_kind: "claude-code") }
    other_hook = Harness::Hook.new(other, home: @home, url: URL)
    @hook.install
    other_hook.install

    assert_equal :present, @hook.settings.state(@hook)
    assert_equal :present, other_hook.settings.state(other_hook)
    assert_equal 2, groups.size
    assert_equal %w[ claude-code claude-code-trabalho ], groups.map { it.dig("hooks", 0, "command")[/([a-z-]+)\.token/, 1] }.sort

    data = JSON.parse(File.read(settings_path))
    edited = data.dig("hooks", "UserPromptSubmit").first
    edited["hooks"][0]["command"] = edited.dig("hooks", 0, "command").sub(URL, "http://127.0.0.1:4000")
    File.write(settings_path, JSON.pretty_generate(data) + "\n")
    assert_equal :changed, @hook.settings.state(@hook), "the address edited"

    assert_equal :written, @hook.settings.register(@hook)
    assert_equal :present, @hook.settings.state(@hook)
    assert_equal 2, groups.size, "the changed entry went and the new one took its place"
    assert_equal :present, other_hook.settings.state(other_hook)
  end

  test "removes the entry and the script, and the keys Brain's entry was alone in, leaving the file as it was" do
    original = JSON.pretty_generate("model" => "opus") + "\n"
    seed ".claude/settings.json", original
    FileUtils.mkdir_p(File.join(@dir, ".config/brain"), mode: 0o700) # the folder the tokens live in, as a connected home has it
    before = tree
    @hook.install

    assert_equal [ :removed, :removed ], @hook.uninstall

    assert_equal before, tree, "the home is as it was"
    assert_equal :missing, @hook.settings.state(@hook)
    assert_equal :missing, @hook.script.state
    assert_equal [ :missing, :missing ], @hook.uninstall, "a second Desconectar finds nothing to remove"
  end

  test "keeps the script while another connected harness still runs it" do
    other = acting_as(:owner) { Harness.create!(slug: "claude-code-trabalho", name: "Claude Code (trabalho)", agent_kind: "claude-code", hook_installed: true) }
    @hook.install

    assert_equal [ nil, :removed ], @hook.uninstall

    assert_equal :present, @hook.script.state
    assert_nil JSON.parse(File.read(settings_path)).dig("hooks", "UserPromptSubmit"), "the entry went"
  end

  test "writes nothing when the settings do not parse or hold hooks in a shape Brain does not edit, and says so without the path" do
    {
      "{ \"model\": " => :unparseable,
      "[1, 2]" => :unsupported,
      JSON.generate("hooks" => []) => :unsupported,
      JSON.generate("hooks" => { "UserPromptSubmit" => {} }) => :unsupported,
      JSON.generate("hooks" => { "UserPromptSubmit" => [ "echo oi" ] }) => :unsupported,
      JSON.generate("hooks" => { "UserPromptSubmit" => [ { "hooks" => {} } ] }) => :unsupported
    }.each do |text, reason|
      seed ".claude/settings.json", text
      refused = assert_raises(Harness::Refused, text) { @hook.install }
      assert_equal reason, refused.reason, text
      assert_equal text, File.read(settings_path), text
    end

    target = File.join(@dir, "do-dono.json")
    File.write(target, "{}")
    File.delete(settings_path)
    File.symlink(target, settings_path)
    refused = assert_raises(Harness::Refused) { @hook.install }
    assert_equal :link, refused.reason
    assert_equal "{}", File.read(target), "a link in the way is never followed"

    %i[ link unparseable unsupported hook_script ].each do |reason|
      assert I18n.exists?("harnesses.refusals.#{reason}", :"pt-BR"), reason
      assert_no_match %r{/}, I18n.t("harnesses.refusals.#{reason}"), reason
    end
  end

  test "quotes a home folder with spaces in the command, and still judges the entry its own" do
    dir = File.realpath(Dir.mktmpdir("brain-hook-home com espaço"))
    File.chmod(0o755, dir)
    home = Harness::Home.new(dir)
    casa = acting_as(:owner) { Harness.create!(slug: "claude-code-casa", name: "Claude Code (casa)", agent_kind: "claude-code") }
    hook = Harness::Hook.new(casa, home:, url: URL)

    hook.install

    entry = JSON.parse(File.read(casa.agent.settings_path(home:)))["hooks"]["UserPromptSubmit"][0]["hooks"][0]
    assert_includes entry["command"], Shellwords.escape(hook.token_file)
    assert_includes entry["command"], Shellwords.escape(hook.script.path)
    assert_equal :present, hook.settings.state(hook)
  ensure
    FileUtils.rm_rf(dir) if dir
  end

  test "follows the config folder: the entry goes to its settings.json, never the home's" do
    FileUtils.mkdir_p(File.join(@dir, "claude-trabalho"))
    config_dir = Harness::ConfigFolder.judge("~/claude-trabalho", home: @home, data_dir: "/nao-existe/brain-dados")
    @harness.update!(config_dir: config_dir)
    hook = Harness::Hook.new(@harness, home: @home, url: URL)

    hook.install

    assert File.file?(File.join(@dir, "claude-trabalho/settings.json"))
    assert_not File.exist?(settings_path)
  end

  test "ships a script of shell and curl that passes the token through a pipe, never an argument, and ends in silence" do
    script = Harness::Hook::SCRIPT.read

    assert script.start_with?("#!/bin/bash\n")
    token_lines = script.lines.map(&:chomp).grep(/\$token\b/)
    assert_equal 2, token_lines.size, "the token is named in its own check and in the pipe, nowhere else"
    assert token_lines.any? { it.start_with?("[ -n \"$token\" ]") }
    assert token_lines.any? { it.include?("<(printf 'Authorization: Bearer %s' \"$token\")") }
    assert token_lines.none? { it.include?("curl") }, "never in curl's arguments"
    assert_match(/\A\s*exit 0\s*\z/, script.lines.last)
    assert_not_includes script, "python"
    assert_not_includes script, "jq"
    assert_includes script, "curl -s -f -m"
  end

  private
    def settings_path = File.join(@dir, ".claude/settings.json")

    def token_path = Harness::TokenFile.new(slug: "claude-code", home: @home).path

    def groups
      JSON.parse(File.read(settings_path)).dig("hooks", "UserPromptSubmit")
    end

    def seed(relative, content, mode: 0o644)
      path = File.join(@dir, relative)
      FileUtils.mkdir_p(File.dirname(path), mode: 0o755)
      File.write(path, content)
      File.chmod(mode, path)
    end

    # Every file and folder under the home, with its bytes and mode.
    def tree
      Dir.glob("**/*", File::FNM_DOTMATCH, base: @dir).reject { File.basename(it) == "." }.sort.to_h do |relative|
        path = File.join(@dir, relative)
        [ relative, File.directory?(path) ? :folder : [ File.binread(path), File.stat(path).mode & 0o777 ] ]
      end
    end
end

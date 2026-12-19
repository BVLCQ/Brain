require "test_helper"
require "open3"
require "tmpdir"

# `brain skill install --agent <agent>` (F-07, spec/03 §4, P4-05): the agent skill, written from the files the MCP prompts
# are served from, into the agent's own folder in the home and nowhere else. A file the user changed, or one Brain did not
# write, is never overwritten unless forced; a link that leads out of the home is refused; every file is 0644. Always in a
# temporary home, never the machine's.
class Brain::Cli::SkillInstallTest < ActiveSupport::TestCase
  CLI_PATH = Rails.root.join("bin/brain").to_s

  setup do
    @home = File.realpath(Dir.mktmpdir("brain-skill-home"))
    @outside = File.realpath(Dir.mktmpdir("brain-skill-outside"))
  end

  teardown do
    FileUtils.rm_rf([ @home, @outside ])
  end

  test "writes the skill into each agent's own folder: SKILL.md, every prompt and the extraction templates, 0644" do
    Brain::Cli::SkillInstall::AGENTS.each do |agent, relative|
      outcome = install(agent)
      folder = File.join(@home, relative, "brain3")

      assert_equal folder, outcome.folder
      assert_equal expected_files.sort, outcome.written.sort, agent
      expected_files.each do |path|
        assert_equal 0o644, File.stat(File.join(folder, path)).mode & 0o777, "#{agent}: #{path}"
      end
      assert_equal 0o644, File.stat(File.join(folder, ".brain-skill.json")).mode & 0o777
    end

    folder = File.join(@home, ".claude/skills/brain3")
    skill = File.read(File.join(folder, "SKILL.md"))
    assert skill.start_with?("---\nname: brain3\n"), "named like Brain 3's MCP server until the switch (B-10)"
    assert_includes skill, "- `prompts/dump.md`: #{Brain::SkillPack.find("dump").description}"
    assert_includes skill, Brain::SkillPack.rules
    assert_includes skill, "servidor\nMCP `#{Brain::Constants::MCP_SERVER_NAME}`", "the server Brain 3 registers, never Brain 2's (B-10)"
    assert_includes skill, "`#{Brain::Launcher::Instance::COMMAND} actions open`"
    assert_not_includes skill, "{{"
    assert_equal Brain::SkillPack.find("todo").body, File.read(File.join(folder, "prompts/todo.md"))
    assert_equal Rails.root.join("app/mcp/resources/templates/extraction/nota.md").read, File.read(File.join(folder, "templates/extraction/nota.md"))
    assert_equal Dir.glob("#{@home}/**/*", File::FNM_DOTMATCH).reject { File.directory?(it) }.size, expected_files.size * 4 + 4,
      "nothing beside the four skill folders"
  end

  test "rewrites nothing when the skill is as Brain wrote it" do
    install("codex")
    outcome = install("codex")

    assert_empty outcome.written
    assert_equal expected_files.size, outcome.unchanged
  end

  test "refuses an agent it does not know, or none, before anything is written" do
    [ nil, "", "gemini", "../../etc", "claude/../../..", "CLAUDE", ".claude" ].each do |agent|
      failure = assert_raises(Brain::Cli::Failure) { install(agent) }

      assert_equal "usage", failure.code
      assert_includes failure.message, "claude, codex, cursor, hermes"
    end
    assert_empty Dir.children(@home)
  end

  test "refuses a file the user changed, or one Brain did not write, unless forced, and writes nothing else meanwhile" do
    install("claude")
    folder = File.join(@home, ".claude/skills/brain3")
    File.write(File.join(folder, "prompts/dump.md"), "minha versão")
    File.delete(File.join(folder, "prompts/week.md"))

    failure = assert_raises(Brain::Cli::Failure) { install("claude") }
    assert_equal "validation", failure.code
    assert_includes failure.message, "prompts/dump.md"
    assert_equal "minha versão", File.read(File.join(folder, "prompts/dump.md"))
    assert_not File.exist?(File.join(folder, "prompts/week.md")), "nothing was written while one file was refused"

    outcome = install("claude", force: true)
    assert_equal %w[ prompts/dump.md prompts/week.md ], outcome.written.sort
    assert_equal Brain::SkillPack.find("dump").body, File.read(File.join(folder, "prompts/dump.md"))

    other = File.join(@home, ".hermes/skills/brain3/SKILL.md")
    FileUtils.mkdir_p(File.dirname(other))
    File.write(other, "a skill de outra pessoa")
    assert_equal "validation", assert_raises(Brain::Cli::Failure) { install("hermes") }.code
    assert_equal "a skill de outra pessoa", File.read(other)
  end

  test "refuses a folder on the way that leads out of the home, and writes nothing there" do
    File.symlink(@outside, File.join(@home, ".claude"))

    failure = assert_raises(Brain::Cli::Failure) { install("claude", force: true) }
    assert_equal "validation", failure.code
    assert_empty Dir.children(@outside)

    dotfiles = File.join(@home, "dotfiles/cursor")
    FileUtils.mkdir_p(dotfiles)
    File.symlink(dotfiles, File.join(@home, ".cursor"))
    install("cursor")
    assert File.file?(File.join(dotfiles, "skills/brain3/SKILL.md")), "a link that stays inside the home is followed"
  end

  test "refuses a file in the way that is a link, even forced, and leaves what it points to alone" do
    folder = File.join(@home, ".codex/skills/brain3")
    FileUtils.mkdir_p(folder)
    target = File.join(@outside, "alvo.md")
    File.write(target, "fora da pasta")
    File.symlink(target, File.join(folder, "SKILL.md"))

    assert_equal "validation", assert_raises(Brain::Cli::Failure) { install("codex", force: true) }.code
    assert_equal "fora da pasta", File.read(target)
  end

  test "never deletes through a subfolder of the skill that links out, even when the manifest names the file" do
    install("claude")
    folder = File.join(@home, ".claude/skills/brain3")
    outside = File.join(@outside, "a.md")
    File.write(outside, "de outra pessoa")
    File.symlink(@outside, File.join(folder, "x"))
    manifest_path = File.join(folder, ".brain-skill.json")
    manifest = JSON.parse(File.read(manifest_path))
    manifest["files"]["x/a.md"] = Digest::SHA256.hexdigest("de outra pessoa")
    File.write(manifest_path, JSON.generate(manifest))

    outcome = install("claude")

    assert_empty outcome.removed
    assert_equal "de outra pessoa", File.read(outside)
  end

  test "refuses a linked subfolder the files need, or a manifest that is a link, before writing anything" do
    install("cursor")
    folder = File.join(@home, ".cursor/skills/brain3")
    FileUtils.rm_rf(File.join(folder, "prompts"))
    FileUtils.mkdir_p(File.join(@home, "outro"))
    File.symlink(File.join(@home, "outro"), File.join(folder, "prompts"))
    File.write(File.join(folder, "SKILL.md"), "mudado")

    failure = assert_raises(Brain::Cli::Failure) { install("cursor", force: true) }
    assert_equal "validation", failure.code
    assert_includes failure.message, "prompts"
    assert_empty Dir.children(File.join(@home, "outro"))
    assert_equal "mudado", File.read(File.join(folder, "SKILL.md")), "nothing was written before the refusal"

    File.delete(File.join(folder, "prompts"))
    manifest = File.join(folder, ".brain-skill.json")
    File.rename(manifest, File.join(@outside, "manifest.json"))
    File.symlink(File.join(@outside, "manifest.json"), manifest)

    assert_equal "validation", assert_raises(Brain::Cli::Failure) { install("cursor", force: true) }.code
    assert_equal "mudado", File.read(File.join(folder, "SKILL.md"))
    assert_not File.exist?(File.join(folder, "prompts"))
  end

  test "removes a file an earlier install wrote and this one does not have, only while it is as Brain wrote it" do
    install("claude")
    folder = File.join(@home, ".claude/skills/brain3")
    manifest_path = File.join(folder, ".brain-skill.json")
    manifest = JSON.parse(File.read(manifest_path))
    File.write(File.join(folder, "prompts/antigo.md"), "antes")
    File.write(File.join(folder, "prompts/mexido.md"), "o dono mexeu")
    manifest["files"].merge!("prompts/antigo.md" => Digest::SHA256.hexdigest("antes"), "prompts/mexido.md" => Digest::SHA256.hexdigest("original"))
    File.write(manifest_path, JSON.generate(manifest))

    outcome = install("claude")

    assert_equal [ "prompts/antigo.md" ], outcome.removed
    assert_not File.exist?(File.join(folder, "prompts/antigo.md"))
    assert_equal "o dono mexeu", File.read(File.join(folder, "prompts/mexido.md"))
    assert_not JSON.parse(File.read(manifest_path))["files"].key?("prompts/mexido.md")
  end

  test "installs into the skills folder of an agent's own config folder, and refuses one out of the home" do
    root = File.join(@home, "claude-trabalho/skills")
    FileUtils.mkdir_p(File.dirname(root))

    outcome = Brain::Cli::SkillInstall.new(agent: "claude", home: @home, root:).call

    assert_equal File.join(root, "brain3"), outcome.folder
    assert File.file?(File.join(root, "brain3/SKILL.md"))
    assert_not File.exist?(File.join(@home, ".claude"))

    failure = assert_raises(Brain::Cli::Failure) { Brain::Cli::SkillInstall.new(agent: "claude", home: @home, root: File.join(@outside, "skills")).call }
    assert_equal "unexpected", failure.code
    assert_empty Dir.children(@outside)
  end

  test "uninstalls what it wrote, then its own folders, and leaves the skills folder and the agent's own folder" do
    FileUtils.mkdir_p(File.join(@home, ".codex/skills"))
    install("codex")

    outcome = Brain::Cli::SkillInstall.new(agent: "codex", home: @home).uninstall

    assert_equal expected_files.sort, outcome.removed.sort
    assert_equal 0, outcome.unchanged
    assert_equal [], Dir.children(File.join(@home, ".codex/skills")), "the skill folder is gone; the skills folder the owner had stays"
    assert_equal [], Brain::Cli::SkillInstall.new(agent: "codex", home: @home).uninstall.removed, "a second uninstall finds nothing"
  end

  test "uninstalls only what is as Brain wrote it, and keeps the manifest that names what stayed" do
    install("hermes")
    folder = File.join(@home, ".hermes/skills/brain3")
    File.write(File.join(folder, "prompts/dump.md"), "o dono mexeu")
    File.write(File.join(folder, "notas.md"), "do dono")

    outcome = Brain::Cli::SkillInstall.new(agent: "hermes", home: @home).uninstall

    assert_not_includes outcome.removed, "prompts/dump.md"
    assert_equal 2, outcome.unchanged
    assert_equal "o dono mexeu", File.read(File.join(folder, "prompts/dump.md"))
    assert_equal "do dono", File.read(File.join(folder, "notas.md"))
    assert File.file?(File.join(folder, ".brain-skill.json")), "the manifest still names the file the owner changed"
    assert_not File.exist?(File.join(folder, "SKILL.md"))
  end

  test "uninstalls nothing through a skill folder that is a link, or one that leads out of the home" do
    FileUtils.mkdir_p(File.join(@outside, "brain3"))
    File.write(File.join(@outside, "brain3/SKILL.md"), "de fora")
    FileUtils.mkdir_p(File.join(@home, ".cursor/skills"))
    File.symlink(File.join(@outside, "brain3"), File.join(@home, ".cursor/skills/brain3"))

    assert_raises(Brain::Cli::Failure) { Brain::Cli::SkillInstall.new(agent: "cursor", home: @home).uninstall }
    assert_equal "de fora", File.read(File.join(@outside, "brain3/SKILL.md"))

    File.symlink(@outside, File.join(@home, ".hermes"))
    assert_raises(Brain::Cli::Failure) { Brain::Cli::SkillInstall.new(agent: "hermes", home: @home).uninstall }
    assert File.exist?(File.join(@outside, "brain3/SKILL.md"))
  end

  # Saúde's drift check (P4-08d) reads the skill back and writes nothing.
  test "reads the skill back as present, missing, stale or changed, writing nothing" do
    skill = Brain::Cli::SkillInstall.new(agent: "codex", home: @home)
    folder = File.join(@home, ".codex/skills/brain3")

    assert_equal :missing, skill.status
    assert_empty Dir.children(@home), "a read makes no folder"

    install("codex")
    assert_equal :present, skill.status

    File.delete(File.join(folder, "prompts/week.md"))
    assert_equal :stale, assert_unwritten(folder) { skill.status }, "a file of Brain's gone: Conectar writes it again"

    install("codex")
    manifest_path = File.join(folder, ".brain-skill.json")
    manifest = JSON.parse(File.read(manifest_path))
    File.write(File.join(folder, "prompts/dump.md"), "da versão anterior")
    manifest["files"]["prompts/dump.md"] = Digest::SHA256.hexdigest("da versão anterior")
    File.write(manifest_path, JSON.generate(manifest))
    assert_equal :stale, assert_unwritten(folder) { skill.status }, "Brain's own file of an earlier install"

    File.write(File.join(folder, "prompts/dump.md"), "o dono mexeu")
    assert_equal :changed, assert_unwritten(folder) { skill.status }

    install("claude")
    File.write(File.join(@home, ".claude/skills/brain3/notas.md"), "do dono")
    assert_equal :present, Brain::Cli::SkillInstall.new(agent: "claude", home: @home).status, "a file of the owner's beside Brain's is his"
    File.delete(File.join(@home, ".claude/skills/brain3/.brain-skill.json"))
    assert_equal :stale, Brain::Cli::SkillInstall.new(agent: "claude", home: @home).status, "without its manifest Desconectar would leave it: Conectar writes it again"

    FileUtils.rm_rf(folder)
    FileUtils.mkdir_p(folder)
    assert_equal :missing, skill.status, "an empty folder holds no skill"
  end

  test "reads the skill of an agent's own config folder, and refuses a link or a folder that leads out of the home" do
    root = File.join(@home, "codex-trabalho/skills")
    FileUtils.mkdir_p(File.dirname(root))
    Brain::Cli::SkillInstall.new(agent: "codex", home: @home, root:).call

    assert_equal :present, Brain::Cli::SkillInstall.new(agent: "codex", home: @home, root:).status
    assert_equal :missing, Brain::Cli::SkillInstall.new(agent: "codex", home: @home).status

    FileUtils.mkdir_p(File.join(@outside, "brain3"))
    FileUtils.mkdir_p(File.join(@home, ".cursor/skills"))
    File.symlink(File.join(@outside, "brain3"), File.join(@home, ".cursor/skills/brain3"))
    assert_raises(Brain::Cli::Failure) { Brain::Cli::SkillInstall.new(agent: "cursor", home: @home).status }

    File.symlink(@outside, File.join(@home, ".hermes"))
    assert_raises(Brain::Cli::Failure) { Brain::Cli::SkillInstall.new(agent: "hermes", home: @home).status }
    assert_equal [ "brain3" ], Dir.children(@outside)

    FileUtils.mkdir_p(File.join(@home, "outra-skill"))
    FileUtils.mkdir_p(File.join(@home, ".claude/skills"))
    File.symlink(File.join(@home, "outra-skill"), File.join(@home, ".claude/skills/brain3"))
    assert_equal "validation", assert_raises(Brain::Cli::Failure) { Brain::Cli::SkillInstall.new(agent: "claude", home: @home).status }.code,
      "a link in Brain's place is not Brain's skill, even one inside the home"

    FileUtils.mkdir_p(File.join(@home, ".codex/skills"))
    File.write(File.join(@home, ".codex/skills/brain3"), "um arquivo")
    assert_raises(Brain::Cli::Failure) { Brain::Cli::SkillInstall.new(agent: "codex", home: @home).status }
  end

  test "installs from bin/brain with no locale, no token and a strict umask, and prints the folder alone" do
    env = { "HOME" => @home, "BRAIN_TOKEN" => "tok-segredo-#{"x" * 30}", "RUBYOPT" => "", "LANG" => nil, "LC_ALL" => nil, "LC_CTYPE" => nil }
    out, err, status = Open3.capture3(env, "/bin/sh", "-c", "umask 077; exec \"$0\" --disable-gems \"$1\" skill install --agent claude", RbConfig.ruby, CLI_PATH)

    assert status.success?, err
    assert_equal "skill do Brain em #{@home}/.claude/skills/brain3: #{expected_files.size} arquivos gravados, 0 já em dia.\n", out
    assert_not_includes out + err, "tok-segredo"
    assert_equal 0o644, File.stat(File.join(@home, ".claude/skills/brain3/prompts/dump.md")).mode & 0o777
    assert_includes File.read(File.join(@home, ".claude/skills/brain3/prompts/dump.md"), encoding: "UTF-8"), "esteira de processamento"

    out, _err, status = Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI_PATH, "skill", "install")
    assert_equal 1, status.exitstatus
    assert_equal "usage", JSON.parse(out).dig("error", "code")

    out, _err, status = Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI_PATH, "skill", "install", "--help")
    assert status.success?
    assert_includes out, "skill install"
  end

  private
    def install(agent, force: false)
      Brain::Cli::SkillInstall.new(agent:, force:, home: @home).call
    end

    # Every file under the folder, with its bytes and mode, the same after the block as before it.
    def assert_unwritten(folder)
      tree = -> { Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).sort.to_h { [ it, File.directory?(File.join(folder, it)) ? :folder : [ File.binread(File.join(folder, it)), File.stat(File.join(folder, it)).mode ] ] } }
      before = tree.call
      yield.tap { assert_equal before, tree.call, "a read writes nothing" }
    end

    def expected_files
      [ "SKILL.md", *Brain::SkillPack.prompts.map { "prompts/#{it.name}.md" }, *%w[ reuniao documento nota conector ].map { "templates/extraction/#{it}.md" } ]
    end
end

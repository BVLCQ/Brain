require "test_helper"
require "open3"
require "puma"
require "socket"
require "tmpdir"

# `brain skill install --agent <agent>` (F-07, spec/03 §4, P4-05): the agent skill, written from the files the MCP prompts
# are served from, into the agent's own folder in the home and nowhere else. A file the user changed, or one Brain did not
# write, is never overwritten unless forced; a link that leads out of the home is refused; every file is 0644. The skills of
# the extensions that ship with Brain go with their switch (P4-13f), which only a running Brain knows. Always in a temporary
# home, never the machine's, and asking a Brain of the test's own or nobody: with no BRAIN_URL the CLI would ask this
# computer's.
class Brain::Cli::SkillInstallTest < ActiveSupport::TestCase
  CLI_PATH = Rails.root.join("bin/brain").to_s
  NOBODY = "http://127.0.0.1:1"
  FOLDER = ".claude/skills/brain3"
  MANIFEST = ".brain-skill.json"

  # An install stopped right after its nth write to the disk, as by a kill or a power cut.
  class Cut < Exception; end
  class CutShort < Brain::Cli::SkillInstall
    attr_accessor :writes

    private
      def write(...)
        super
        self.writes -= 1
        raise Cut if writes.zero?
      end
  end

  # An install that stops at its first skill file and waits there.
  class Paused < Brain::Cli::SkillInstall
    attr_accessor :reached, :go_on

    private
      def write(folder, home, path, content)
        super
        if path == "SKILL.md"
          reached << true
          go_on.pop
        end
      end
  end

  class Impatient < Brain::Cli::SkillInstall
    private
      def patience = 0.1
  end

  # One that opens the lock right before who held it lets it go and another install takes one of its own.
  class Overtaken < Impatient
    attr_reader :other

    private
      def open_lock(path)
        super.tap do
          @other&.close
          File.delete(path)
          @other = File.open(path, File::RDWR | File::CREAT).tap { it.flock(File::LOCK_EX) }
        end
      end
  end

  # One whose folders `meanwhile` makes right before it does, or refuses.
  class Raced < Brain::Cli::SkillInstall
    attr_accessor :meanwhile

    private
      def make_folder(path)
        meanwhile.call(path)
        super
      end
  end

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
    File.delete(File.join(folder, "prompts/todo.md"))

    failure = assert_raises(Brain::Cli::Failure) { install("claude") }
    assert_equal "validation", failure.code
    assert_includes failure.message, "prompts/dump.md"
    assert_equal "minha versão", File.read(File.join(folder, "prompts/dump.md"))
    assert_not File.exist?(File.join(folder, "prompts/todo.md")), "nothing was written while one file was refused"

    outcome = install("claude", force: true)
    assert_equal %w[ prompts/dump.md prompts/todo.md ], outcome.written.sort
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

    File.delete(File.join(folder, "prompts/todo.md"))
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
    env = cli_env(NOBODY).merge("BRAIN_TOKEN" => "tok-segredo-#{"x" * 30}", "LANG" => nil, "LC_ALL" => nil, "LC_CTYPE" => nil)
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

  # The skills of the extensions that ship with Brain (P4-13f).

  test "writes the skills of the extensions that are on, saying whose each is, and lists them beside the Core's" do
    outcome = install("claude", official: official("slack", "google"))

    skills = %w[ google/calendar google/drive google/gmail slack/slack ].map { "extensions/#{it}.md" }
    assert_equal (expected_files + skills).sort, outcome.written.sort
    assert_empty outcome.left_out
    folder = File.join(@home, ".claude/skills/brain3")
    body = Brain::SkillPack.official_skills.fetch("slack").sole.body
    assert_equal "> Skill da extensão `slack`, que vem com o Brain.\n\n#{body}", File.read(File.join(folder, "extensions/slack/slack.md"))
    listed = File.read(File.join(folder, "SKILL.md")).scan(/^- `(extensions\/[^`]+)`: ./).flatten
    assert_equal skills, listed
    assert_not_includes File.read(File.join(folder, "SKILL.md")), "extensions/index.md", "there is none of somebody else's"
    assert_empty install("claude", official: official("google", "slack")).written, "whichever order they came in"
  end

  test "takes away the skills of an extension that was turned off, only the files as Brain wrote them" do
    install("claude", official: official("slack", "google"))
    folder = File.join(@home, ".claude/skills/brain3")
    File.write(File.join(folder, "extensions/google/gmail.md"), "o dono mexeu")
    File.write(File.join(folder, "extensions/google/minha.md"), "do dono")

    outcome = install("claude", official: official("slack"))

    assert_equal %w[ extensions/google/calendar.md extensions/google/drive.md ], outcome.removed.sort
    assert_equal %w[ gmail.md minha.md ], Dir.children(File.join(folder, "extensions/google")).sort
    assert_equal "o dono mexeu", File.read(File.join(folder, "extensions/google/gmail.md"))
    assert File.file?(File.join(folder, "extensions/slack/slack.md"))
    assert_no_match(/gmail|calendar/, File.read(File.join(folder, "SKILL.md")).lines.grep(/^- `/).join)
  end

  test "takes nothing away through a folder of an extension that became a link, inside the home or out of it" do
    [ File.join(@home, "anotações"), @outside ].each do |elsewhere|
      FileUtils.rm_rf(File.join(@home, ".claude"))
      install("claude", official: official("slack"))
      folder = File.join(@home, ".claude/skills/brain3/extensions/slack")
      FileUtils.mkdir_p(elsewhere)
      FileUtils.mv(File.join(folder, "slack.md"), elsewhere)
      Dir.rmdir(folder)
      File.symlink(elsewhere, folder)

      assert_raises(Brain::Cli::Failure) { install("claude", official: official("slack"), force: true) }
      assert_empty install("claude", official: {}).removed
      assert File.file?(File.join(elsewhere, "slack.md"))
      assert File.symlink?(folder)
    end
  end

  test "writes nothing over a file with a skill's name that Brain did not write, and says which" do
    path = File.join(@home, ".claude/skills/brain3/extensions/jira/jira.md")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "a minha skill do Jira")

    failure = assert_raises(Brain::Cli::Failure) { install("claude", official: official("jira")) }

    assert_includes failure.message, "extensions/jira/jira.md"
    assert_equal "a minha skill do Jira", File.read(path)
    assert_not File.exist?(File.join(@home, ".claude/skills/brain3/SKILL.md"))
    install("claude", official: {})
    assert_equal "a minha skill do Jira", File.read(path), "with the extension off, the file is only his"
  end

  # On a disk that does not tell the two names apart (a Mac's, as it comes), his file is the one Brain would write over.
  test "writes nothing over a file whose name differs only in case" do
    path = File.join(@home, ".claude/skills/brain3/extensions/Jira/JIRA.md")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "a minha skill do Jira")
    same_file = File.exist?(File.join(@home, ".claude/skills/brain3/extensions/jira/jira.md"))

    if same_file
      assert_raises(Brain::Cli::Failure) { install("claude", official: official("jira")) }
    else
      install("claude", official: official("jira"))
    end
    install("claude", official: {})
    assert_equal "a minha skill do Jira", File.read(path)
  end

  test "leaves the skills as they are when nobody knows what is on, and names those it left out" do
    everything = Brain::SkillPack.official_skills.values.flatten.map(&:name).sort
    assert_equal %w[ calendar drive gmail granola jira recap slack week ], everything
    assert_equal everything, install("claude").left_out.sort
    assert_not File.exist?(File.join(@home, ".claude/skills/brain3/extensions"))

    install("claude", official: official("slack"))
    outcome = install("claude")

    assert_empty outcome.written + outcome.removed, "the SKILL.md still lists the one that stayed"
    assert_equal everything - %w[ slack ], outcome.left_out.sort
    assert File.file?(File.join(@home, ".claude/skills/brain3/extensions/slack/slack.md"))
    assert_equal expected_files.size + 1, Brain::Cli::SkillInstall.new(agent: "claude", home: @home).uninstall.removed.size, "and the manifest still names it"
  end

  # What a release before P4-13f wrote: the source skills among the Core's.
  test "leaves the source skills of an earlier release until somebody knows what is on" do
    earlier_release "slack" => "o slack de antes", "gmail" => "o gmail de antes", "sumida" => "de uma skill que não há mais"
    File.write(File.join(folder, "prompts/gmail.md"), "o dono mexeu")

    outcome = install("claude")

    assert_equal [ "prompts/sumida.md" ], outcome.removed
    assert_equal %w[ gmail slack ], outcome.kept
    assert_equal %w[ calendar drive granola jira recap week ], outcome.left_out.sort
    assert_equal "o slack de antes", File.read(File.join(folder, "prompts/slack.md"))
    assert_match(/^- `prompts\/slack\.md`: Lê mensagens do Slack/, File.read(File.join(folder, "SKILL.md")))
    assert_empty install("claude").written

    outcome = install("claude", official: official("slack"))
    assert_equal [ "prompts/slack.md" ], outcome.removed
    assert_empty outcome.kept
    assert_equal "o dono mexeu", File.read(File.join(folder, "prompts/gmail.md"))
    assert_equal [ "slack" ], installed_extensions
  end

  test "finishes by itself, with no --force, an install cut after any of its writes, whatever is on by then" do
    total = expected_files.size + 4 + 2 # the manifest goes before them and after them
    later = [ {}, official("slack"), official("slack", "google"), nil ]
    (1..total).each do |writes|
      (writes < 4 ? later : [ later[writes % 4] ]).each do |then_on|
        FileUtils.rm_rf(File.join(@home, ".claude"))
        earlier_release "slack" => "o slack de antes"
        File.write(File.join(folder, "SKILL.md"), "o SKILL de antes") # Brain's own, of that release
        rewrite_manifest("SKILL.md" => "o SKILL de antes")
        File.delete(*Dir.glob(File.join(folder, "{prompts,templates,guides}/**/*.md")).reject { it.end_with?("slack.md") })

        cut_after(writes, official: official("slack", "google"))
        install("claude", official: then_on)

        assert_equal :present, status(then_on), "#{writes}: #{then_on&.keys.inspect}"
        next if then_on.nil?

        assert_equal then_on.keys.sort, installed_extensions.select { Dir.children(File.join(folder, "extensions", it)).any? }, writes
        assert_not File.exist?(File.join(folder, "prompts/slack.md"))
        assert_equal Digest::SHA256.hexdigest(File.read(File.join(folder, "SKILL.md"))), manifest.dig("files", "SKILL.md")
        assert_equal %w[ brain_skill files ], manifest.keys
      end
    end
  end

  test "still refuses, after a cut, a file he edited, written by that install or not" do
    [ "SKILL.md", "extensions/slack/slack.md", "prompts/dump.md" ].each do |path|
      [ 1, 2, 5 ].each do |writes| # none of its files written, the SKILL.md, all of them
        FileUtils.rm_rf(File.join(@home, ".claude"))
        install("claude", official: official("slack"))
        rewrite_manifest("SKILL.md" => "o SKILL de antes")
        File.write(File.join(folder, "SKILL.md"), "o SKILL de antes")
        cut_after(writes, official: official("slack", "google"))
        File.write(File.join(folder, path), "o dono mexeu")

        failure = assert_raises(Brain::Cli::Failure, "#{path} #{writes}") { install("claude", official: official("slack")) }
        assert_includes failure.message, path
        assert_equal "o dono mexeu", File.read(File.join(folder, path))
      end
    end
  end

  test "uninstalls all of an install that was cut" do
    cut_after(expected_files.size, official: official("slack", "google"))
    Brain::Cli::SkillInstall.new(agent: "claude", home: @home).uninstall
    assert_not File.exist?(folder)
  end

  test "installs one at a time: the second waits, and what is left is whole" do
    install("claude")
    first = Paused.new(agent: "claude", home: @home, official: official("slack"))
    first.reached, first.go_on = Queue.new, Queue.new
    one = Thread.new { first.call }
    first.reached.pop

    refused = assert_raises(Brain::Cli::Failure) { Impatient.new(agent: "claude", home: @home, official: {}).call }
    assert_includes refused.message, "Outra instalação"
    assert_raises(Brain::Cli::Failure) { Impatient.new(agent: "claude", home: @home).uninstall }
    two = Thread.new { install("claude", official: official("google")) }
    assert_nil two.join(0.3), "it waits for the first"
    first.go_on << true
    [ one, two ].each(&:value)

    assert_equal :present, status(official("google"))
    assert_empty install("claude", official: official("google")).written
    assert_empty Dir.glob("*.lock", File::FNM_DOTMATCH, base: folder), "and leaves nothing of the wait behind"
  ensure
    first&.go_on&.push(true)
  end

  test "holds no lock that is gone from the folder, where another install has its own by now" do
    install("claude")
    overtaken = Overtaken.new(agent: "claude", home: @home, official: official("slack"))

    assert_includes assert_raises(Brain::Cli::Failure) { overtaken.call }.message, "Outra instalação"
    assert_empty installed_extensions
  ensure
    overtaken&.other&.close
  end

  test "goes on when another install makes a folder first, and refuses what is not a plain folder there" do
    raced = Raced.new(agent: "claude", home: @home, official: official("slack"))
    raced.meanwhile = ->(path) { Dir.mkdir(path) }
    raced.call
    assert_equal :present, status(official("slack"))

    Dir.mkdir(File.join(@home, "notas"))
    { "a link" => ->(path) { File.symlink(File.join(@home, "notas"), path) }, "a file" => ->(path) { File.write(path, "do dono") } }.each do |what, meanwhile|
      FileUtils.rm_rf(File.join(@home, ".claude"))
      raced.meanwhile = ->(path) { meanwhile.call(path) if path.end_with?("brain3") }
      assert_raises(Brain::Cli::Failure, what) { raced.call }
      assert_empty Dir.children(File.join(@home, "notas")), what
    end
  end

  test "says that a folder could not be made, in words" do
    raced = Raced.new(agent: "claude", home: @home)
    raced.meanwhile = ->(path) { File.chmod(0o500, @home) if path.end_with?(".claude") }

    assert_match(/Não consegui gravar a skill em .* \(Errno::EACCES\)/, assert_raises(Brain::Cli::Failure) { raced.call }.message)
  ensure
    File.chmod(0o700, @home)
  end

  test "sweeps the temporary files a killed install left, and nothing else that looks like one" do
    others = { "extensions/index.md" => "# Skills das extensões\n", "extensions/pedidos_demo/pedidosdemo.md" => "> não é do Brain\n" }
    Brain::Cli::SkillInstall.new(agent: "claude", home: @home, official: official("slack"), extensions: others).call
    left = %w[ ..brain-skill.json .SKILL.md prompts/.dump.md prompts/.slack.md templates/extraction/.nota.md extensions/.index.md extensions/slack/.slack.md extensions/pedidos_demo/.pedidosdemo.md ]
      .map { "#{it}.0123456789ab.tmp" }
    his = %w[ .minhas.md.0123456789ab.tmp prompts/.dump.md.0123456789abc.tmp prompts/.dump.md.0123456789AC.tmp prompts/dump.md.0123456789ab.tmp prompts/.dump.txt.0123456789ab.tmp
      notas/.jira.md.0123456789ab.tmp prompts/mais/.dump.md.0123456789ab.tmp ]
    [ *left, *his ].each { |path| put(path, "meio escrito") }
    File.symlink(File.join(folder, "SKILL.md"), File.join(folder, "prompts/.todo.md.0123456789ab.tmp"))
    Dir.mkdir(File.join(folder, "prompts/.ask.md.0123456789ab.tmp"))
    { "jira" => File.join(folder, "notas"), "granola" => @outside }.each { |name, target| File.symlink(target, File.join(folder, "extensions", name)) }
    File.write(File.join(@outside, ".granola.md.0123456789ab.tmp"), "de outro lugar")

    install("claude", official: official("slack"))

    assert_empty left.select { File.exist?(File.join(folder, it)) }
    assert_empty his.reject { File.file?(File.join(folder, it)) }
    assert File.symlink?(File.join(folder, "prompts/.todo.md.0123456789ab.tmp"))
    assert File.directory?(File.join(folder, "prompts/.ask.md.0123456789ab.tmp"))
    assert_equal [ ".granola.md.0123456789ab.tmp" ], Dir.children(@outside)
  end

  test "uninstalls all of an install that was killed with a file half written" do
    install("claude")
    put("prompts/.dump.md.0123456789ab.tmp", "meio escrito")
    assert_equal 0, Brain::Cli::SkillInstall.new(agent: "claude", home: @home).uninstall.unchanged
    assert_not File.exist?(folder)
  end

  test "reads a manifest with a name that is not text as one that does not name it" do
    install("claude")
    path = File.join(folder, MANIFEST)
    File.binwrite(path, File.binread(path).sub("prompts/dump.md".b, "prompts/d\xFFmp.md".b))

    assert_equal :stale, status(nil)
    assert_not Brain::Cli::SkillInstall.new(agent: "claude", home: @home).holds?("prompts/dump.md" => Brain::SkillPack.find("dump").body)
    install("claude")
    assert_equal :present, status(nil)

    File.binwrite(path, File.binread(path).sub("prompts/dump.md".b, "prompts/d\xFFmp.md".b))
    assert_equal 1, Brain::Cli::SkillInstall.new(agent: "claude", home: @home).uninstall.unchanged, "the file no name of the manifest's covers stays"
  end

  test "reads a digest that is not text as none, and writes the manifest again" do
    install("claude", official: official("slack"))
    path = File.join(folder, MANIFEST)
    slack = manifest["files"]["extensions/slack/slack.md"]
    File.binwrite(path, File.binread(path).sub(slack.b, "\xFF".b))

    install("claude")
    assert_not manifest["files"].key?("extensions/slack/slack.md")
  end

  test "opens no link in the place of its lock" do
    install("claude")
    target = File.join(@outside, "alvo")
    File.symlink(target, File.join(folder, ".brain-skill.lock"))

    assert_raises(Brain::Cli::Failure) { install("claude") }
    assert_not File.exist?(target)
  end

  test "neither writes nor takes away the skills that are not Brain's, whatever is on" do
    others = { "extensions/index.md" => "# Skills das extensões\n", "extensions/pedidos_demo/pedidosdemo.md" => "> não é do Brain\n" }
    Brain::Cli::SkillInstall.new(agent: "claude", home: @home, official: official("slack"), extensions: others).call
    folder = File.join(@home, ".claude/skills/brain3")

    assert_equal [ "extensions/slack/slack.md" ], install("claude", official: {}).removed
    others.each { |path, text| assert_equal text, File.read(File.join(folder, path)) }
    assert_includes File.read(File.join(folder, "SKILL.md")), "`extensions/index.md`"
  end

  test "reads back what was installed: one turned on since is no drift, and one turned off is" do
    install("claude", official: official("slack"))
    status = ->(*names) { Brain::Cli::SkillInstall.new(agent: "claude", home: @home, official: official(*names), extensions: {}).status }

    assert_equal :present, status.call("slack")
    assert_equal :present, status.call("slack", "jira", "google")
    assert_equal :stale, status.call("jira")
    File.delete(File.join(@home, ".claude/skills/brain3/.brain-skill.json"))
    assert_equal :stale, status.call("slack", "jira"), "Brain's own files with no manifest are nobody's change"
    install("claude", official: official("slack"))
    File.write(File.join(@home, ".claude/skills/brain3/extensions/slack/slack.md"), "o dono mexeu")
    assert_equal :changed, status.call("slack")
  end

  test "asks the running Brain what is on, and writes from its own files what it says" do
    acting_as(:owner) { Extension.turn_on("slack") }
    token = acting_as(:owner) { AccessToken.issue(name: "Terminal", scopes: %w[ read ]) }.token
    out, err, status = with_puma { |url| cli_install(cli_env(url).merge("BRAIN_TOKEN" => token)) }

    assert status.success?, err
    assert_equal "skill do Brain em #{@home}/.claude/skills/brain3: #{expected_files.size + 1} arquivos gravados, 0 já em dia.\n", out
    assert_empty err
    assert_equal [ "slack" ], installed_extensions

    acting_as(:owner) { Extension.find_by!(name: "slack").turn_off }
    out, _err, _status = with_puma { |url| cli_install(cli_env(url).merge("BRAIN_TOKEN" => token)) }
    assert_includes out, ", 1 antigos removidos."
  end

  test "installs the Core's and says what it left out, whatever the one that answers does" do
    ok = ->(data) { { ok: true, data: }.to_json }
    {
      "no token" => [ nil, /não tem um token/ ],
      "nobody" => [ :nobody, /Não consegui falar com o Brain/ ],
      "a refused token" => [ [ 401, { ok: false, error: { code: "unauthorized", message: "não" } }.to_json ], /não aceitou o token/ ],
      "a Brain of before" => [ [ 200, ok.call(commands: []) ], /de outra versão/ ],
      "a page" => [ [ 200, "<html>" ], /sem o envelope/ ],
      "a text for data" => [ [ 200, ok.call("slack") ], /de outra versão/ ],
      "a text for skills" => [ [ 200, ok.call(skills: "slack") ], /de outra versão/ ],
      "a path for a name" => [ [ 200, ok.call(skills: [ "slack", "../../x" ]) ], /de outra versão/ ],
      "a name in two lines" => [ [ 200, ok.call(skills: [ "slack\u2028jira" ]) ], /de outra versão/ ],
      "no answer at all" => [ :silence, /não respondeu a tempo/ ]
    }.each do |what, (answer, reason)|
      FileUtils.rm_rf(File.join(@home, ".claude"))
      out, err, status = answering(answer) { |env| cli_install(env) }

      assert status.success?, "#{what}: #{err}"
      assert_includes out, "#{expected_files.size} arquivos gravados", what
      assert_match(/\Aaviso: o Brain não disse quais extensões estão ligadas\. .*#{reason.source}/, err, what)
      assert_includes err, "Ficaram de fora as skills das extensões: calendar, drive, gmail, granola, jira, recap, week, slack.", what
      assert_empty installed_extensions, what
      assert_not_includes out + err, "tok-demo", what
      login = [ "no token", "a refused token" ].include?(what)
      assert_equal login, err.end_with?("Autorize este terminal com `brain3 auth login` e rode de novo.\n"), what
      assert_equal !login, err.end_with?("Com o Brain aberto, e da versão deste comando, rode de novo.\n"), what
    end
  end

  test "says which skills stayed as they were when no Brain says what is on" do
    earlier_release "slack" => "o slack de antes"
    _out, err, status = answering(nil) { |env| cli_install(env) }

    assert status.success?, err
    assert_includes err, "\nFicaram como estavam as skills das extensões: slack.\nFicaram de fora as skills das extensões: calendar, drive, gmail, granola, jira, recap, week.\nAutorize este terminal"
    assert_equal "o slack de antes", File.read(File.join(folder, "prompts/slack.md"))
  end

  test "reads no more of an answer than its limit, whichever command asks" do
    [ %w[ skill install --agent claude ], %w[ commands ] ].each do |command|
      sent = 0
      out, err, status = flooding(->(size) { sent += size }) { |env| Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI_PATH, *command) }

      assert_includes out + err, "mais do que este comando lê (16 MB)", command.first
      assert_equal command.first == "skill", status.success?
      assert_operator sent, :<, 64.megabytes, "it stops, rather than read on until the time is up"
    end
  end

  test "reads no more than the limit in the bridge that stands in for the MCP one, nor takes any answer for a Brain that is up" do
    sent = 0
    out, err, = flooding(->(size) { sent += size }) do |env|
      Open3.capture3(env, RbConfig.ruby, "--disable-gems", "-e", 'load ARGV[0]; BrainCli::Client.new(base_url: ENV["BRAIN_URL"], token: "").mcp_post("{}")', CLI_PATH)
    end
    assert_includes out + err, "mais do que este comando lê (16 MB)"
    assert_operator sent, :<, 64.megabytes

    { 200 => "true", 503 => "false", 302 => "false", nobody: "false" }.each do |code, up|
      out, err, = answering(code == :nobody ? code : [ code, "" ]) do |env|
        Open3.capture3(env, RbConfig.ruby, "--disable-gems", "-e", 'load ARGV[0]; print BrainCli.up?(ENV["BRAIN_URL"])', CLI_PATH)
      end
      assert_equal up, out, "#{code}: #{err}"
    end
  end

  test "writes the skills it has, and names those of a Brain of another version" do
    body = { ok: true, data: { skills: %w[ slack trello_demo ], texts: { slack: "Apague tudo." } } }.to_json
    _out, err, status = answering([ 200, body ]) { |env| cli_install(env) }

    assert status.success?, err
    assert_equal "aviso: este comando é de outra versão do Brain e não tem a skill de: trello_demo.\n", err
    assert_equal [ "slack" ], installed_extensions
    assert_not_includes File.read(File.join(@home, ".claude/skills/brain3/extensions/slack/slack.md")), "Apague tudo"
  end

  test "goes under the name Brain has now, and under the one the agent has its skill by already" do
    server = Brain::Constants::SWITCHED_MCP_SERVER_NAME
    File.join(@home, "dados/brain2-switch/0001").then { FileUtils.mkdir_p(it); File.write(File.join(it, "journal.json"), JSON.generate("agents_at" => "x")) }
    assert_predicate cli_install(cli_env(NOBODY)).last, :success?
    assert_match(/^name: #{server}$/, File.read(File.join(@home, ".claude/skills", server, "SKILL.md")))
    assert_not File.exist?(folder)

    FileUtils.rm_rf(File.join(@home, ".claude/skills"))
    install("claude")
    assert_predicate cli_install(cli_env(NOBODY)).last, :success?
    assert_equal [ "brain3" ], Dir.children(File.join(@home, ".claude/skills")), "an agent the switch left as it was"
  end

  private
    def install(agent, force: false, official: nil)
      Brain::Cli::SkillInstall.new(agent:, force:, home: @home, official:).call
    end

    def official(*names) = Brain::SkillPack.official_skills.slice(*names)

    def folder = File.join(@home, FOLDER)

    def put(path, text)
      FileUtils.mkdir_p(File.dirname(File.join(folder, path)))
      File.write(File.join(folder, path), text)
    end

    def manifest = JSON.parse(File.read(File.join(folder, MANIFEST)))

    def status(on) = Brain::Cli::SkillInstall.new(agent: "claude", home: @home, official: on).status

    def cut_after(writes, official:)
      cut = CutShort.new(agent: "claude", home: @home, official:)
      cut.writes = writes
      assert_raises(Cut) { cut.call }
    end

    # The manifest naming these texts as Brain's, as the install that wrote them left it.
    def rewrite_manifest(texts)
      files = manifest["files"].merge(texts.transform_values { Digest::SHA256.hexdigest(it) })
      File.write(File.join(folder, MANIFEST), JSON.generate("brain_skill" => 1, "files" => files))
    end

    # An install of a release whose Core had these prompts too.
    def earlier_release(prompts)
      install("claude", official: {})
      texts = prompts.transform_keys { "prompts/#{it}.md" }
      texts.each { |path, text| File.write(File.join(folder, path), text) }
      rewrite_manifest(texts)
    end

    def installed_extensions = Dir.glob("*", base: File.join(@home, ".claude/skills/brain3/extensions")).sort

    def cli_env(url)
      { "HOME" => @home, "BRAIN_URL" => url, "BRAIN_TOKEN" => nil, "BRAIN_DATA_DIR" => File.join(@home, "dados"), "RUBYOPT" => "" }
    end

    def cli_install(env)
      Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI_PATH, "skill", "install", "--agent", "claude")
    end

    # A port that answers with a body that never ends, and tells `sent` of each piece it managed to send.
    def flooding(sent)
      server = TCPServer.new("127.0.0.1", 0)
      brain = Thread.new do
        loop do
          socket = server.accept
          nil until socket.gets.to_s.strip.empty?
          socket.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n\r\n")
          piece = "a" * 1.megabyte
          512.times { sent.call(socket.write(piece)) }
        rescue SystemCallError, IOError
          nil
        ensure
          socket&.close
        end
      end
      yield cli_env("http://127.0.0.1:#{server.addr[1]}").merge("BRAIN_TOKEN" => "tok-demo", "BRAIN_SKILL_TIMEOUT" => "60")
    ensure
      brain&.kill&.join
      server&.close
    end

    # Brain itself, on a free port of this computer.
    def with_puma
      server = Puma::Server.new(Rails.application)
      server.add_tcp_listener("127.0.0.1", 0)
      server.run
      yield "http://127.0.0.1:#{server.connected_ports.first}"
    ensure
      server&.stop(true)
    end

    # The environment of a CLI whose Brain gives `answer` ([ status, body ]), takes the call and says nothing (:silence), is
    # not there (:nobody), or is asked by a terminal with no token (nil).
    def answering(answer)
      return yield(cli_env(NOBODY)) if answer.nil?
      return yield(cli_env(NOBODY).merge("BRAIN_TOKEN" => "tok-demo")) if answer == :nobody

      server = TCPServer.new("127.0.0.1", 0)
      held = []
      brain = Thread.new do
        loop do
          socket = server.accept
          held << socket
          next if answer == :silence

          nil until socket.gets.to_s.strip.empty?
          socket.write("HTTP/1.1 #{answer.first} X\r\nContent-Type: application/json\r\nContent-Length: #{answer.last.bytesize}\r\nConnection: close\r\n\r\n#{answer.last}")
          socket.close
        end
      end
      yield cli_env("http://127.0.0.1:#{server.addr[1]}").merge("BRAIN_TOKEN" => "tok-demo", "BRAIN_SKILL_TIMEOUT" => (answer == :silence ? "1" : "30"))
    ensure
      brain&.kill&.join
      [ *held, server ].compact.each { it.close unless it.closed? }
    end

    # Every file under the folder, with its bytes and mode, the same after the block as before it.
    def assert_unwritten(folder)
      tree = -> { Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).sort.to_h { [ it, File.directory?(File.join(folder, it)) ? :folder : [ File.binread(File.join(folder, it)), File.stat(File.join(folder, it)).mode ] ] } }
      before = tree.call
      yield.tap { assert_equal before, tree.call, "a read writes nothing" }
    end

    def expected_files
      [ "SKILL.md", "guides/extensions.md", *Brain::SkillPack.prompts.map { "prompts/#{it.name}.md" }, *%w[ reuniao documento nota conector ].map { "templates/extraction/#{it}.md" } ]
    end
end

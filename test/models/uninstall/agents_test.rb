require "test_helper"
require_relative "../../support/fake_harness_machine"

# What Brain registered in the owner's agents, in an uninstall (P8-20): it goes by Desconectar's own code, only when the token in the
# agent's file is this Brain's, and what stays is said with where it is.
class Uninstall::AgentsTest < ActiveSupport::TestCase
  include ConnectedAgent, DiskFixtures

  setup do
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false)
    Run.where(kind: Harness::Connectable::RUN_KINDS).delete_all
    AccessToken.where(harness: harnesses(:claude_code)).update_all(revoked_at: Time.current)
  end

  test "takes the server, the hook, the token, the rules and the skill of each agent, and keeps what is his" do
    config = write(".claude.json", JSON.pretty_generate("tema" => "claro", "mcpServers" => { "forno" => { "command" => "/bin/forno" } }) + "\n")
    before = config.read
    connect_agent
    connect_agent("codex")
    acting_as(:owner) { harnesses(:claude_code).rules_file.write([ "Read" ]) }
    assert_equal [ "Claude Code", "Codex" ], agents.names

    assert_empty leave

    assert_equal before, config.read
    assert_empty files.grep(/brain|recall/)
    assert_empty agents.names
    assert_empty AccessToken.active.where.not(harness: nil)
    assert_equal 2, Event.where(action: "harness_disconnected").count
  end

  test "names each thing that went although it was not as Brain writes it, and nothing that was" do
    connect_agent
    connect_agent("codex")
    assert_empty agents.tap { |mine| acting_as(:owner) { mine.call } }.changed.map(&:to_s)

    connect_agent
    connect_agent("codex")
    edit(".claude.json") { it["mcpServers"]["brain3"]["env"] = { "FORNO" => "2" } }
    edit(".claude/settings.json") { it["hooks"].values.first.first["hooks"].first["timeout"] = 30 }
    script = path(".config/brain/hooks/recall.sh")
    script.write("#{script.read}# minha linha\n")
    mine = agents

    assert_empty acting_as(:owner) { mine.call }

    assert_equal [ "Claude Code, em ~/.claude.json: o registro do Brain.", "Claude Code, em ~/.claude/settings.json: o que o agente roda a cada mensagem.",
      "Claude Code, em ~/.config/brain/hooks/recall.sh: o programa que o agente roda a cada mensagem." ], mine.changed.map(&:to_s)
    assert_not script.exist?
  end

  test "names an entry he made his own, which stays, and does not say that it went" do
    connect_agent
    edit(".claude.json") { it["mcpServers"]["brain3"] = { "command" => "/bin/forno" } }
    mine = agents

    left = acting_as(:owner) { mine.call }

    assert_match(%r{\AClaude Code, em ~/\.claude\.json: o servidor com o nome deste Brain não é mais o que ele pôs}, left.sole.to_s)
    assert_empty mine.changed
    assert_equal "/bin/forno", JSON.parse(path(".claude.json").read).dig("mcpServers", "brain3", "command")
  end

  test "names after a second try the entry he made his own, which the first had found" do
    connect_agent
    edit(".claude.json") { it["mcpServers"]["brain3"] = { "command" => "/bin/forno" } }
    settings = path(".claude/settings.json")
    changing = -> { just_before(File, :chmod) { settings.write("#{settings.read} ") } }
    changing.call

    assert_match(/o servidor com o nome deste Brain não é mais o que ele pôs/, leave.sole.to_s)
    assert_equal 2, Event.where(action: "harness_disconnected").count
  end

  test "leaves whole an agent that another Brain of this computer connected since" do
    connect_agent
    write(".config/brain/agents/claude-code.token", "token-do-outro-brain-da-padaria-demo\n") # secret-scan: allow
    before = @harness_machine.tree

    left = leave

    assert_equal [ :agent_of_another, "~/.claude" ], [ left.sole.key, left.sole.values[:path] ]
    assert_equal before, @harness_machine.tree
  end

  test "takes its own with the token of an earlier Conectar, revoked or not" do
    connect_agent
    harnesses(:claude_code).access_tokens.update_all(revoked_at: Time.current)

    assert_empty leave
    assert_empty files.grep(/brain|recall/)
  end

  test "names the files that are closed, broken or changed by hand, and goes on with the others" do
    connect_agent
    connect_agent("codex")
    connect_agent("hermes")
    write(".claude.json", "{ cortado")
    skill = files.find { it.start_with?(".codex/skills") && it.end_with?("SKILL.md") }
    File.write(path(skill), "minhas palavras")

    left = leave.map(&:to_s)

    assert_equal 2, left.size
    assert_empty left.grep(/tente de novo/), "there is no Brain to try with"
    assert_match(%r{\AClaude Code, em ~/\.claude\.json: o arquivo tem um erro.*Para tirar à mão, apague dali}, left.first)
    assert_match(%r{\ACodex, em ~/\.codex/skills/brain3: a skill do Brain foi mudada à mão}, left.last)
    assert_equal "minhas palavras", path(skill).read
    assert_empty files.grep(/\.hermes.*brain/)
    assert_not path(".config/brain/agents/claude-code.token").exist?
  end

  test "tries again an agent that writes its config meanwhile, and names one that never stops" do
    connect_agent
    config = path(".claude.json")
    just_before(File, :chmod) { config.write(config.read.sub("{", "{ \"aberto\": 1,")) }
    assert_empty leave
    assert_equal({ "aberto" => 1 }, JSON.parse(config.read).except("mcpServers"))

    connect_agent
    writing = -> { just_before(File, :chmod) { config.write("#{config.read} "); writing.call } }
    writing.call
    assert_match(/Claude Code, em ~\/\.claude\.json: o agente está aberto/, leave.sole.to_s)
  end

  test "names after a second try what went in the first, and leaves an agent another Brain connected between the two" do
    connect_agent
    edit(".claude/settings.json") { it["hooks"].values.first.first["hooks"].first["timeout"] = 30 }
    config = path(".claude.json")
    just_before(File, :chmod) { config.write("#{config.read} ") }
    mine = agents
    assert_empty acting_as(:owner) { mine.call }
    assert_equal [ "Claude Code, em ~/.claude/settings.json: o que o agente roda a cada mensagem." ], mine.changed.map(&:to_s)

    connect_agent
    edit(".claude/settings.json") { it["hooks"].values.first.first["hooks"].first["timeout"] = 30 }
    just_before(File, :chmod) { config.write("#{config.read} ") }
    token = path(".config/brain/agents/claude-code.token")
    # The other Brain connects the agent as soon as this one's token is gone.
    another = -> { just_after(File, :delete) { token.exist? ? another.call : token.write("token-do-outro-brain-da-padaria-demo\n") } } # secret-scan: allow
    another.call
    mine = agents
    left = acting_as(:owner) { mine.call }
    assert_equal :agent_of_another, left.sole.key
    assert_equal 1, mine.changed.size, "what went before is named all the same"
    assert_equal "token-do-outro-brain-da-padaria-demo\n", token.read
  end

  test "says that an agent with a job under way stays" do
    connect_agent
    Run.create!(kind: "harness_test", status: Run::STATUSES[:queued], presence: "owner", actor_kind: "owner", arguments: { "harness" => harnesses(:claude_code).id })

    assert_match(%r{\AClaude Code, em ~/\.claude: Claude Code já tem um trabalho em andamento}, leave.sole.to_s)
  end

  test "takes a skill the terminal wrote for an agent never connected, unless it may be another Brain's" do
    install = -> { Brain::Cli::SkillInstall.new(agent: "cursor", home: @harness_machine.root).call }
    install.call

    assert_equal [ "Cursor" ], agents.names
    assert_equal :agent_of_another, leave(shared: true).sole.key
    assert_includes files, ".cursor/skills/brain3/SKILL.md"

    assert_no_difference(-> { Harness.count }) { assert_empty leave }
    assert_not_includes files, ".cursor/skills/brain3/SKILL.md"
  end

  test "takes the terminal's authorization only when it is this Brain's" do
    mine = acting_as(:owner) { AccessToken.issue(scopes: %w[ read ], name: "Terminal da padaria") }.token
    [ "", "{", "[]", "{}", { token: "de-outro-brain" }.to_json ].each do |content| # secret-scan: allow
      write(".config/brain/cli.json", content)
      assert_empty agents.forget_terminal
      assert path(".config/brain/cli.json").exist?, content.inspect
    end

    write(".config/brain/cli.json", { url: "http://127.0.0.1:3000", token: mine }.to_json)
    assert_empty agents.forget_terminal
    assert_not path(".config/brain/cli.json").exist?
    assert_empty agents.forget_terminal

    path("fora.json").write({ token: mine }.to_json)
    path(".config/brain/cli.json").make_symlink(path("fora.json"))
    assert_match(%r{autorização do terminal, em ~/\.config/brain/cli\.json}, agents.forget_terminal.sole.to_s)
  end

  private
    def agents(shared: false) = Uninstall::Agents.new(shared:)
    def leave(**) = acting_as(:owner) { agents(**).call }
    def path(relative) = Pathname(@harness_machine.root).join(relative)
    def files = @harness_machine.tree.reject { |_, held| held == :folder }.keys - [ ".local/bin/brain3" ]
    def edit(relative) = JSON.parse(path(relative).read).then { |held| yield held; path(relative).write(JSON.pretty_generate(held)) }
    def write(relative, content) = path(relative).tap { it.dirname.mkpath && it.write(content) }
end

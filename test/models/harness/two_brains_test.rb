require "test_helper"

# Two Brains with one history on one computer (ADR-0016 item 26): a copy of the backup restored in another data folder knows the tokens of
# the Brain it was made from, whose connection is still the one in the agent's files. The copy and the restore are the real ones.
class Harness::TwoBrainsTest < ActiveSupport::TestCase
  include QuietWatchMachine, Restoring, ConnectedAgent, DiskFixtures

  setup do
    @original = Pathname(Dir.mktmpdir("brain-original-")).realpath
    @here = @health_machine.data_dir
    @health_machine.data_dir = @original
    connect_agent("codex")
  end

  teardown { FileUtils.rm_rf(@original) }

  test "a restored copy leaves the original's connection whole, in Desconectar, in its undo and in the complete uninstall" do
    restore_the_copy_here
    acting_as(:owner) { harness.rules_file.write([ "Read" ]) }
    before = @harness_machine.tree
    assert harness.connected?, "its rows say that it connected the agent"
    assert harness.access_tokens.any?, "and it knows the token"

    left = acting_as(:owner) { Uninstall::Agents.new(shared: false).call }
    assert_equal [ [ :agent_of_another, "~/.codex" ] ], left.map { [ it.key, it.values[:path] ] }
    acting_as(:owner) { harness.events.find_by!(action: "harness_connected").undo }
    assert_equal before, @harness_machine.tree

    harness.update!(mcp_registered: true, cli_installed: true, skill_installed: true)
    assert acting_as(:owner) { harness.disconnect }.another
    assert_equal before, @harness_machine.tree
    assert_not harness.connected?
    assert_empty harness.access_tokens.active
  end

  test "Saúde says that the connection is another's, by a copy, by a stranger, and no more once Conectar takes it here" do
    @harness_machine.install_cli
    assert_empty harness.drift, "the original's own"
    restore_the_copy_here
    harness.update!(mcp_registered: true, cli_installed: true, skill_installed: true, hook_installed: true)
    assert_equal [ :of_another ], harness.drift
    finding = Health::Checks.agents
    assert_equal [ "aviso", "agents" ], [ finding.level, finding.link ]
    assert_includes finding.cause, "Codex: outro Brain deste computador tomou a conexão dele"

    connect_agent("codex")
    assert_empty harness.drift
    Harness::TokenFile.new(slug: "codex", home: @harness_machine.home).write("token-do-outro-brain-da-padaria-demo") # secret-scan: allow
    assert_equal [ :of_another ], harness.drift, "one whose token nobody here issued"
  end

  test "the way out it is told of works: Conectar here takes the agent, and Desconectar then takes it all away" do
    restore_the_copy_here

    connect_agent("codex")

    assert_not harness.taken_by_another?
    assert_empty acting_as(:owner) { harness.disconnect }.refusals
    assert_empty @harness_machine.tree.keys.grep(/agents|skills\/brain3/)
  end

  test "a folder copied by hand, its token still working in both, is told from the original" do
    @health_machine.data_dir = @here

    assert harness.access_tokens.active.any?
    assert acting_as(:owner) { harness.disconnect }.another
  end

  test "a Brain whose folder was moved, or is reached by a link, lets go of its own agent" do
    File.symlink(@original, link = @workspace.join("atalho"))
    @health_machine.data_dir = link
    assert_not harness.taken_by_another?

    FileUtils.mv(@original, moved = @workspace.join("mudou"))
    @health_machine.data_dir = moved
    assert_not harness.taken_by_another?
    assert_not acting_as(:owner) { harness.disconnect }.another
    assert_empty @harness_machine.tree.keys.grep(/agents|skills\/brain3/)
  end

  test "a Brain at another address, and one that went back to a copy from before the token, let go of their own agent" do
    @harness_machine.define_singleton_method(:base_url) { "http://127.0.0.1:4100" }
    assert_not harness.taken_by_another?

    AccessToken.where(harness:).delete_all
    assert_not harness.taken_by_another?, "the mark names this folder"
  end

  test "a stranger's token is a stranger's, its folder there or gone" do
    AccessToken.where(harness:).delete_all
    @health_machine.data_dir = @here
    assert harness.taken_by_another?

    FileUtils.rm_rf(@original)
    assert harness.taken_by_another?
  end

  test "a connection from before the mark goes by the token and the port, and one nobody can read is left" do
    mark.delete
    assert_not harness.taken_by_another?

    config = Pathname(@harness_machine.root).join(".codex/config.toml")
    said = config.read
    config.write(said.sub("127.0.0.1:3000", "localhost:3000"))
    assert_not harness.taken_by_another?, "he may open Brain by either name"
    config.write(said.sub(":3000", ":3100"))
    assert harness.taken_by_another?

    config.write(+"\xFF")
    removal = acting_as(:owner) { harness.disconnect }
    assert_equal({ server: :unparseable, token_file: :unparseable, skill: :unparseable }, removal.refusals.transform_values(&:reason))
    assert harness.leftover?, "there is a Desconectar to press again"
    config.write(said)
    assert_empty acting_as(:owner) { harness.disconnect }.refusals
    assert_empty @harness_machine.tree.keys.grep(/agents|skills\/brain3/)
  end

  test "a mark that is not of the token there, or is no mark, says nothing" do
    [ "", "[]", "{", "\xFF", JSON.generate("token" => "outro", "data_dir" => @original.to_s), JSON.generate("token" => 1, "data_dir" => 2) ].each do |text|
      mark.binwrite(text)
      assert_nil token_file.signed_by, text.inspect
    end

    mark.delete
    File.symlink(@workspace.join("nada"), mark)
    assert acting_as(:owner) { harness.disconnect }.unread
  end

  test "Conectar cut between the mark and the token leaves the token that was there with no mark of another's" do
    before = File.read(token_file.path)
    @health_machine.data_dir = @here
    writes = 0
    refuse_token = -> { just_before(File, :rename) { (writes += 1) == 2 ? raise(Errno::EACCES) : refuse_token.call } }
    refuse_token.call

    assert_raises(Harness::Refused) { acting_as(:owner) { harness.install_token(%w[ read ]) } }

    assert_equal before, File.read(token_file.path)
    assert_nil token_file.signed_by
    assert_equal 1, harness.access_tokens.active.count, "the new one was revoked"
  end

  test "the uninstall of a copy leaves the original's terminal authorization, and says so" do
    mine = acting_as(:owner) { AccessToken.issue(scopes: %w[ read ], name: "Terminal da padaria") }.token
    file = Pathname(@harness_machine.root).join(".config/brain/cli.json")
    agents = Uninstall::Agents.new(shared: false)

    file.write({ url: "http://127.0.0.1:3100", token: mine }.to_json)
    assert_not agents.terminal?
    assert_equal [ :terminal_of_another ], agents.forget_terminal.map(&:key)
    assert file.exist?

    file.write({ url: "http://localhost:3000", token: mine }.to_json)
    assert agents.terminal?
    assert_empty agents.forget_terminal
    assert_not file.exist?
  end

  private
    def harness = Harness.find_by!(slug: "codex")
    def token_file = Harness::TokenFile.new(slug: "codex", home: @harness_machine.home)
    def mark = Pathname(token_file.mark_path)

    # The original's copy of the backup, restored in the Brain of this process's data folder, which never had the agent.
    def restore_the_copy_here
      source
      write_rows live_path, %w[ harnesses access_tokens ]
      copy = make_copy
      @health_machine.data_dir = @here
      AccessToken.where(harness:).delete_all
      assert_equal "succeeded", restore(copy)["status"], Backup::Restore.job.read.inspect
      become data.join("storage", primary)
      first_start
    end
end

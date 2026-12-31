require "test_helper"
require_relative "../../support/switching"

# His agents in the switch from Brain 2 and in the way back (P9-03b, spec/09 §4, ADR-0036), on a scratch home where three agents are connected to
# this Brain and all four read a Brain 2: there and back, a cut between any two moves, what is left alone, and what else follows the name.
class Brain2::AgentsTest < ActiveSupport::TestCase
  include Switching, ConnectedAgent

  OF_ANOTHER_PROGRAM = "so-do-forno"
  CONFIGS = { "claude-code" => ".claude.json", "codex" => ".codex/config.toml", "cursor" => ".cursor/mcp.json", "hermes" => ".hermes/config.yaml" }.freeze
  CONNECTED = %w[ claude-code codex hermes ].freeze
  # The moves of this step: the journal's, each config's, and of the skill the file that is read first and the list of what Brain wrote.
  OURS = ->(*paths) { paths.any? { File.basename(it.to_s).in?(%w[ journal.json .claude.json mcp.json SKILL.md .brain-skill.json ]) } }

  setup do
    import_brain2
    @link = Pathname(@harness_machine.root).join("bin/brain").tap { it.dirname.mkpath; File.symlink(@brain2.join("brain"), it) }
    write ".claude.json", JSON.pretty_generate("numStartups" => 3, "mcpServers" => { "forno" => { "command" => "forno", "env" => { "TOKEN" => OF_ANOTHER_PROGRAM } },
      "brain" => { "type" => "stdio", "command" => "/opt/homebrew/bin/brain", "args" => [ "mcp" ], "env" => { "BRAIN_HOME" => @brain2.to_s } }, "padaria" => {} }) + "\n"
    write ".codex/config.toml", "model = \"o4\"\n\n# >>> brain: servidor MCP somente-leitura (gerenciado por `brain harness`) >>>\n[mcp_servers.brain]\ncommand = #{@brain2.join("brain").to_s.to_json}\nargs = [\"mcp\"]\n# <<< brain <<<\n\n[mcp_servers.forno]\ncommand = \"forno\"\nenv = { TOKEN = \"#{OF_ANOTHER_PROGRAM}\" }\n"
    write ".cursor/mcp.json", JSON.pretty_generate("mcpServers" => { "brain" => { "command" => @link.to_s, "args" => [ "mcp" ] } })
    write ".hermes/config.yaml", "model: qwen # o modelo\nmcp_servers:\n  brain:\n    command: #{@brain2}/brain\n    args:\n    - mcp\n    enabled: true\n  forno:\n    command: forno\n"
    @first = home
    CONNECTED.each { connect_agent(it) }
    keep_home
  end

  test "there and back: this Brain is brain in each agent, Brain 2's entry is out and kept, and each file comes back byte for byte" do
    assert_equal %w[ brain3 brain3 brain3 ], names
    run = switch!

    assert_equal [ "concluido", "feito" ], [ run.status, step(run).state ], step(run).message
    assert_equal %w[ brain brain brain ], names
    CONFIGS.each_value { |file| assert_not_includes read(file), @brain2.to_s, file }
    assert_equal({}, JSON.parse(read(".cursor/mcp.json"))["mcpServers"], "one that is not connected here reads nobody")
    assert_equal [ "alone", false, 4, [] ], standing.then { [ it.state, it.incomplete?, it.away["agents"], it.left ] }
    skills("brain").zip(skills("brain3")).each { |now, was| assert_equal [ true, false ], [ now.join("SKILL.md").file?, was.exist? ] }
    assert_match(/^name: brain$/, skills("brain").first.join("SKILL.md").read)
    assert_in_order

    back = go_back!
    assert_equal [ "concluido", "feito" ], [ back.status, step(back).state ], step(back).message
    assert_same_home @as_before
    assert_equal [ "returned", {} ], standing.then { [ it.state, it.lost ] }
    assert_in_order
    acting_as(:owner) { connected.each(&:disconnect) }
    assert_equal @first, home.slice(*@first.keys), "and Desconectar leaves what was there before Conectar"
  end

  test "a cut before any move of the switch can go on, and can go back" do
    claude_and_cursor
    each_cut(-> { start_switch }, fresh: -> { anew }, only: OURS) do |run, where|
      resume(run)
      assert_equal "concluido", switch!(run).status, where
      assert_equal [ "brain", false, 2 ], [ harness("claude-code").server_name, standing.incomplete?, Brain2::Aside.current.registrations ], where
      assert_in_order where
      back = go_back!
      assert_same_home @as_before, "#{where}: #{step(back).message}"
    end

    each_cut(-> { start_switch }, fresh: -> { anew }, only: OURS) do |_, where|
      next if Brain2::Aside.current.nil?

      assert_equal "concluido", go_back!.status, where
      assert_same_home @as_before, where
    end
  end

  test "a cut before any move of the way back can go on, and can switch again" do
    claude_and_cursor
    there = -> { switch!; start_back }
    each_cut(there, fresh: -> { anew }, only: OURS) do |run, where|
      resume(run)
      assert_equal "concluido", go_back!(run).status, where
      assert_equal [ @as_before, "returned" ], [ home, standing.state ], where
    end

    each_cut(there, fresh: -> { anew }, only: OURS) do |_, where|
      switch!
      assert_equal [ "brain", "alone", false ], [ harness("claude-code").server_name, standing.state, standing.incomplete? ], where
      back = go_back!
      assert_same_home @as_before, "#{where}: #{step(back).message}"
    end
  end

  test "goes back with the extension off, on a database that knows nothing of the switch, and in an agent it no longer knows" do
    switch!
    turn_off "brain2_import"
    Run.where(kind: Brain2::Switch::KINDS).each { |run| run.steps.each(&:delete); run.delete }
    forget_the_agents
    back = go_back!
    assert_equal [ "concluido", "feito" ], [ back.status, step(back).state ], step(back).message
    assert_same_home @as_before
    assert_not Brain2::Aside.current.keeps?
  end

  test "an agent left on the way back keeps its entry until he mends it, holds nothing else, and gets it back byte for byte" do
    codex, claude, skill = path(".codex/config.toml"), path(".claude.json"), path(".claude/skills/brain/SKILL.md")
    {
      changed: [ codex, "Codex", ->(text) { text.sub("# <<< Brain 3 <<<", "\n[mcp_servers.brain.tools.x]\napproval_mode = \"approve\"\n# <<< Brain 3 <<<") } ],
      skill_changed: [ skill, "Claude Code", ->(text) { "#{text}\nnota minha\n" } ],
      old_taken: [ claude, "Claude Code", ->(text) { JSON.pretty_generate(JSON.parse(text).tap { it["mcpServers"]["brain3"] = { "command" => "outro" } }) + "\n" } ],
      occupied: [ path(".cursor/mcp.json"), "Cursor", ->(_) { JSON.pretty_generate("mcpServers" => { "brain" => nil }) } ],
      read_only: [ codex, "Codex", nil ]
    }.each do |why, (file, agent, change)|
      anew
      install_brain2
      switch!
      as_it_was, mode = file.binread, file.stat.mode
      change ? file.binwrite(change.(as_it_was)) : file.chmod(0o444)
      his = home[file.relative_path_from(@harness_machine.root).to_s]

      gate = way_back.lines.map(&:to_s).join
      [ "“#{agent}” fica como está, e o registro do Brain 2 dele continua guardado aqui", words(:why, why), words(:todo, why) ].each { assert_includes gate, it }
      back = go_back!
      said = "O registro do Brain 2 em #{agent} continua guardado aqui: #{words(:why, why)}. #{I18n.t("brain2_switch.agents.mend")}"
      assert_equal [ "concluido", "aviso", said ], [ back.status, step(back).state, step(back).message ]
      assert_equal [ his, @before ], [ home[file.relative_path_from(@harness_machine.root).to_s], @machine.picture ], "#{why}: his file stays, and all of the rest is back"
      assert_equal [ false, "returned_short", { "agents" => 1 }, [ why ], true ], standing.then { [ it.open?, it.state, it.lost, it.owed.map(&:left), it.way_back? ] }
      assert_equal 1, Brain2::Aside.current.agents.size, "of the others nothing stays"
      assert_equal({ "agents" => 3, "lines" => 1, "outcome" => "short", "services" => 3 }, returns.last.particulars) unless why == :occupied || why == :old_taken

      # What he does with the rest in the meantime is his: the second way back is about the agent alone.
      acting_as(:owner) { Preference.current.change_auto_sync(enabled: true, prov: "declarado", source: "painel") }
      @machine.agents.children.each(&:delete)
      again = go_back!
      assert_equal [ "concluido", %w[ pulado pulado aviso feito feito ], said ], [ again.status, again.steps.map(&:state), step(again).message ]
      assert_equal [ "rest_short", 0 ], returns.last.particulars.values_at("outcome", "agents")

      file.chmod(mode)
      file.binwrite(as_it_was)
      assert_equal [ nil ], standing.owed.map(&:left)
      assert_match(/já pode voltar/, standing.owed.sole.kept_words)
      last = go_back!
      assert_equal [ "concluido", %w[ pulado pulado feito feito feito ] ], [ last.status, last.steps.map(&:state) ], step(last).message
      assert_same_home @as_before, why
      assert_equal [ [], true, { "agents" => 1, "lines" => 0, "outcome" => "rest", "services" => 0 } ], [ @machine.agents.children, AutoSync::Settings.current.enabled?, returns.last.particulars ]
      assert_equal [ false, {}, [] ], standing.then { [ it.way_back?, it.aside.agents, it.owed ] }
      assert_equal I18n.t("brain2_switch.refusals.nothing_kept"), assert_raises(Brain::Error::Validation) { way_back }.message
      acting_as(:owner) { Preference.current.change_auto_sync(enabled: false, prov: "declarado", source: "painel") }
    end
  end

  test "an agent left with its changed entry can be disconnected instead, and gets Brain 2's back" do
    switch!
    write ".codex/config.toml", read(".codex/config.toml").sub("[mcp_servers.brain]\n", "[mcp_servers.brain]\nstartup_timeout_sec = 9\n")
    go_back!
    acting_as(:owner) { harness("codex").disconnect }
    assert_equal "feito", step(go_back!).state
    assert_equal @first[".codex/config.toml"].first.lines.sort, home[".codex/config.toml"].first.lines.sort, "in a file that changed since it goes to the end"
  end

  test "an older database that lost the agents still knows this Brain's own entry, and says truly what it cannot tell" do
    switch!
    write ".codex/config.toml", read(".codex/config.toml").sub("[mcp_servers.brain]\n", "[mcp_servers.brain]\nstartup_timeout_sec = 9\n")
    write ".claude.json", read(".claude.json").sub("claude-code.token", "outro.token")
    codex, claude = read(".codex/config.toml"), read(".claude.json")
    forget_the_agents
    assert_equal [ :taken ], standing.left.map(&:left), "only the one that reads no token file of ours is somebody else's"

    back = go_back!
    { "Codex" => :changed, "Claude Code" => :occupied }.each { |agent, why| assert_includes step(back).message, "O registro do Brain 2 em #{agent} continua guardado aqui: #{words(:why, why)}." }
    assert_equal [ codex, claude, @as_before[".hermes/config.yaml"] ], [ read(".codex/config.toml"), read(".claude.json"), home[".hermes/config.yaml"] ]
    write ".codex/config.toml", codex.sub("startup_timeout_sec = 9\n", "")
    write ".claude.json", claude.sub("outro.token", "claude-code.token")
    go_back!
    assert_same_home @as_before
  end

  test "a new switch keeps what an agent still waits for, in the one journal that is read" do
    switch!
    whole = read(".codex/config.toml")
    write ".codex/config.toml", whole.sub("[mcp_servers.brain]\n", "[mcp_servers.brain]\nstartup_timeout_sec = 9\n")
    go_back!
    run = switch!
    assert_equal [ "concluido", 1, 4, "alone" ], [ run.status, Brain2::Aside.place.children.size, Brain2::Aside.current.registrations, standing.state ]
    assert_equal [ 4, 3 ], Event.where(action: "run_brain2_set_aside").order(:id).map { it.particulars["agents"] }, "the one it did not change is not counted"
    write ".codex/config.toml", whole
    go_back!
    assert_same_home @as_before
    assert_equal @before, @machine.picture
  end

  test "a cut before any move of the second way back can go on, or be asked again" do
    claude_and_cursor
    there = lambda do
      switch!
      whole = read(".claude.json")
      write ".claude.json", whole.sub('"type": "stdio"', '"type": "outro"')
      go_back!
      write ".claude.json", whole
      start_back
    end
    each_cut(there, fresh: -> { anew }, only: OURS, at_least: 5) do |run, where|
      resume(run)
      assert_equal "concluido", go_back!(run).status, where
      assert_equal [ @as_before, "returned", false ], [ home, standing.state, Brain2::Aside.current.keeps? ], where
    end
    each_cut(there, fresh: -> { anew }, only: OURS, at_least: 5) do |_, where|
      go_back! if standing.way_back?
      assert_equal [ @as_before, false ], [ home, Brain2::Aside.current.keeps? ], where
    end
  end

  test "an entry leaves the journal once it is read back in its agent, and only then" do
    switch!
    inside = -> { Brain2::Aside.place.glob("**/*").select(&:file?).map(&:read).join }
    assert_includes inside.call, "/opt/homebrew/bin/brain"
    go_back!
    [ "/opt/homebrew/bin/brain", "BRAIN_HOME" ].each { assert_not_includes inside.call, it }

    # Its open agent writes the old file over before the last step reads it again: it is not back.
    switch!
    old = read(".cursor/mcp.json")
    run = start_back
    watch = ->(_, to) { to.to_s == path(".hermes/config.yaml").to_s ? write(".cursor/mcp.json", old) : just_before(File, :rename, &watch) }
    just_before(File, :rename, &watch)
    go_back!(run)
    assert_equal [ [ "Cursor" ], 1 ], [ standing.owed.map { it.place.name }, Brain2::Aside.current.registrations ]
    go_back!
    assert_same_home @as_before
  end

  test "Brain 2's entry that he put back himself is back, however he wrote it" do
    switch!
    write ".cursor/mcp.json", JSON.generate("mcpServers" => { "brain" => { "command" => "#{@brain2}/brain", "args" => [ "mcp" ], "env" => { "A" => "1" } } })
    his = read(".cursor/mcp.json")
    assert_equal "feito", step(go_back!).state
    assert_equal [ his, false ], [ read(".cursor/mcp.json"), Brain2::Aside.current.keeps? ]
  end

  test "a config folder that is the agent's own is one agent, and the one that is connected" do
    acting_as(:owner) { harness("codex").change_config_folder(path(".codex").to_s, url: ConnectedAgent::URL) }
    perform_enqueued_jobs
    before = home
    said = plan.lines.map(&:to_s)
    assert_equal 2, said.join.scan("Codex").size, said.join("\n")
    assert_includes said.join, "“Codex, na pasta de config que você deu”", "the one that is connected"
    assert_includes said.map(&:strip), "“Cursor”", "the only one left with no Brain"
    switch!
    assert_equal "brain", harness("codex").server_name
    go_back!
    assert_equal before, home
  end

  test "a config file he closed to writing is left both ways, and said, while Conectar does as it did" do
    path(".codex/config.toml").chmod(0o444)
    before = home[".codex/config.toml"]
    assert_includes plan.lines.map(&:to_s), "“Codex” fica como está: #{words(:why, :read_only)}."
    run = switch!
    assert_equal [ "Codex ficou como estava: #{words(:why, :read_only)}.", before ], [ step(run).message, home[".codex/config.toml"] ]
    assert_equal [ "feito", before ], [ step(go_back!).state, home[".codex/config.toml"] ]

    acting_as(:owner) { harness("codex").disconnect }
    connect_agent "codex"
    assert_equal "0444", path(".codex/config.toml").stat.mode.to_s(8).last(4)
  end

  test "a name that is there with nothing in it is taken, and a server with only an address is nobody's of ours" do
    codex = read(".codex/config.toml").sub(/# >>> brain: .*?# <<< brain <<<\n/m, "[mcp_servers.brain]\nurl = \"http://127.0.0.1:9\"\n")
    write ".claude.json", JSON.pretty_generate(JSON.parse(read(".claude.json")).tap { it["mcpServers"].delete("brain"); it["mcpServers"]["brain"] = nil })
    write ".codex/config.toml", codex
    write ".hermes/config.yaml", read(".hermes/config.yaml").sub(/^  brain:\n(    .*\n)+/, "  brain:\n")
    before = home
    run = switch!
    [ "Claude Code", "Codex", "Hermes" ].each { assert_includes step(run).message, "#{it} ficou como estava: #{words(:why, :taken)}." }
    assert_equal %w[ brain3 brain3 brain3 ], names
    changed = home.reject { |file, what| before[file] == what }.keys | (before.keys - home.keys)
    assert_equal [ ".cursor/mcp.json", ".local/bin/brain" ], changed.grep_v(/Applications/).sort, "the app takes its name whatever his agents have"
    assert_equal "feito", step(go_back!).state
    assert_same_home before
  end

  test "a server that comes to the place of Brain 2's entry between the look and the write stays" do
    acting_as(:owner) { harness("codex").disconnect }
    switch!
    foreign = "[mcp_servers.brain]\ncommand = \"outro\"\nargs = []\n"
    run = start_back
    watch = ->(_, to) { to.to_s.include?("config.toml") ? write(".codex/config.toml", foreign) : just_before(File, :chmod, &watch) }
    just_before(File, :chmod, &watch)
    go_back!(run)
    assert_equal [ foreign, [ :occupied ] ], [ read(".codex/config.toml"), standing.owed.map(&:left) ]
  end

  test "keeps Brain 2's own entry alone, for him alone, and tells nobody what is in the files" do
    log = StringIO.new
    was, Rails.logger = Rails.logger, ActiveSupport::Logger.new(log)
    write ".codex/config.toml", read(".codex/config.toml") + "[mcp_servers.brain3.x]\n" # Brain's own, changed by hand: it is left, and said
    said = plan.lines.map(&:to_s).join + JSON.generate(plan.to_h)
    run = switch!
    icon, kept = Brain2::Aside.place.glob("**/*").select(&:file?).partition { it.to_s.include?(".app.kept/") }

    assert_equal "aviso", step(run).state
    assert kept.any? { it.read.include?("/opt/homebrew/bin/brain") }
    kept.each { |file| assert_equal [ 0o600, 0o700, false ], [ file.stat.mode & 0o777, file.dirname.stat.mode & 0o777, file.read.include?(OF_ANOTHER_PROGRAM) ], file.basename.to_s }
    assert_equal [ true, 0o700 ], [ icon.any?, Brain2::Aside.place.children.sole.stat.mode & 0o777 ], "an icon is moved whole, as it was, to a folder only he opens"
    assert_not_includes [ said, log.string, Event.all.to_json, Run.all.to_json, run.steps.to_json ].join, OF_ANOTHER_PROGRAM
    assert_equal [ { "agents" => 3, "icons" => 1, "lines" => 1, "services" => 3 } ], Event.where(action: "run_brain2_set_aside").map(&:particulars)
  ensure
    Rails.logger = was
  end

  test "the journal has Brain 2's entry, on the disk, before the agent's file changes" do
    flushed = []
    disk, Brain2::Aside.disk = Brain2::Aside.disk, DurableSpy.new
    Brain2::Aside.disk.before_file = ->(file) { flushed = JSON.parse(File.read(file))["agents"].to_h.keys if file.end_with?("journal.json") }
    CONFIGS.each_value do |file|
      anew
      install_brain2
      flushed, then_flushed = [], nil
      watch = ->(_, to) { to.to_s == path(file).to_s ? then_flushed = flushed.dup : just_before(File, :rename, &watch) }
      just_before(File, :rename, &watch)
      switch!
      assert_includes then_flushed, path(file).to_s, file
    end
  ensure
    Brain2::Aside.disk = disk
  end

  test "leaves whole, and says by name, an agent with something that is not this Brain 2's or was changed by hand" do
    other = write_bakery(@workspace.join("outra")).tap { it.join("brain").write("#!\n") }
    brain = ->(entry) { ->(data) { data["mcpServers"]["brain"] = entry } }
    {
      taken: [ brain.({ "command" => "/usr/bin/pao", "args" => [ "mcp" ] }), brain.({ "command" => "#{other}/brain", "args" => [ "mcp" ] }), brain.({ "command" => "brain", "args" => [ "mcp" ] }),
        brain.({ "command" => "#{@brain2}/brain", "args" => [ "mcp" ], "env" => { "BRAIN_HOME" => other.to_s } }), brain.({ "command" => "#{@brain2}/brain", "args" => %w[ mcp --tudo ] }),
        brain.({ "command" => "#{@brain2}/outro", "args" => [ "mcp" ] }), brain.("texto") ],
      changed: [ ->(data) { data["mcpServers"]["brain3"]["env"] = { "A" => "1" } } ],
      skill_changed: [ ->(_) { path(".claude/skills/brain3/SKILL.md").write("meu") }, ->(_) { path(".claude/skills/brain/notas.md").tap { it.dirname.mkpath }.write("minha") } ],
      unread: [ ->(data) { data.replace("mcpServers" => []) } ]
    }.each do |why, changes|
      changes.each_with_index do |change, at|
        anew
        install_brain2
        write ".claude.json", JSON.pretty_generate(JSON.parse(read(".claude.json")).tap(&change))
        mine = home.select { |file, _| file.start_with?(".claude") }
        words = "Claude Code ficou como estava: #{I18n.t(why, scope: "brain2_switch.agents.why")}."

        assert_includes plan.lines.map(&:to_s), "“Claude Code” fica como está: #{I18n.t(why, scope: "brain2_switch.agents.why")}."
        next if at.positive? # judged the same way: one switch is enough

        run = switch!
        assert_equal [ "concluido", "aviso", words ], [ run.status, step(run).state, step(run).message ]
        assert_equal mine, home.select { |file, _| file.start_with?(".claude") }, why
        assert_equal %w[ brain brain ], names.last(2), "the others go"
        assert_equal [ [ why ], false ], standing.then { [ it.left.map(&:left), it.incomplete? ] }
        assert_equal "brain3", harness("claude-code").server_name unless why == :unread
        go_back!
        assert_equal mine, home.select { |file, _| file.start_with?(".claude") }, why
      end
    end
  end

  test "never takes the entry of another Brain 3 of this computer for its own, there or back, and says so" do
    another_brain_takes "claude-code"
    mine = claude
    [ "“Claude Code” fica como está: #{words(:why, :another)}.", I18n.t("brain2_switch.agents.connect") ].each { assert_includes plan.lines.map(&:to_s), it }
    run = switch!
    assert_equal [ "concluido", "aviso", "Claude Code ficou como estava: #{words(:why, :another)}. #{I18n.t("brain2_switch.agents.connect")}" ], [ run.status, step(run).state, step(run).message ]
    assert_equal [ mine, %w[ brain brain ] ], [ claude, names.last(2) ], "the others go"
    assert_equal [ [ :another ], false ], standing.then { [ it.left.map(&:left), it.incomplete? ] }

    another_brain_takes "codex"
    codex = home.select { |file, _| file.start_with?(".codex") }
    back = go_back!
    assert_includes step(back).message, "O registro do Brain 2 em Codex continua guardado aqui: #{words(:why, :another)}."
    assert_equal [ mine, codex ], [ claude, home.select { |file, _| file.start_with?(".codex") } ]
    assert_equal @as_before[".hermes/config.yaml"], home[".hermes/config.yaml"]

    connect_agent("codex")
    go_back!
    assert_equal [ "brain3", true ], [ harness("codex").server_name, read(".codex/config.toml").include?(@brain2.to_s) ], "the way out it is told of works"
  end

  test "an agent that only another Brain 3 connected is left there, and the way back has nothing to say of it" do
    another_brain_takes "claude-code"
    Harness.find_by!(slug: "claude-code").destroy!
    mine = claude
    switch!
    assert_equal mine, claude
    assert_not_includes step(go_back!).message.to_s, "Claude Code"
    assert_equal mine, claude
  end

  test "gives Brain 2's entry back beside another Brain 3's, where its place is free" do
    switch!
    another_brain_takes "cursor"
    Harness.find_by!(slug: "cursor").destroy!
    theirs = JSON.parse(read(".cursor/mcp.json"))["mcpServers"]
    assert_equal %w[ brain3 ], theirs.keys

    assert_equal [ "concluido", "feito" ], go_back!.then { [ it.status, step(it).state ] }
    assert_equal theirs.merge(JSON.parse(@as_before[".cursor/mcp.json"].first)["mcpServers"]), JSON.parse(read(".cursor/mcp.json"))["mcpServers"]
    assert_equal [ "returned", {} ], standing.then { [ it.state, it.aside.agents ] }
  end

  test "an agent whose token's mark does not read is left and said, and holds neither job" do
    before, unread = home, ->(kind) { path(".config/brain/agents/#{kind}.brain").tap(&:delete).make_symlink(path(".claude.json")) }
    unread.("claude-code")
    mine = claude
    run = switch!
    assert_equal [ "concluido", "aviso", true ], [ run.status, step(run).state, step(run).message.start_with?("Claude Code ficou como estava: #{words(:why, :another)}.") ]
    assert_equal [ mine, %w[ brain brain ] ], [ claude, names.last(2) ]

    unread.("codex")
    back = go_back!
    assert_equal [ "concluido", "aviso", false ], [ back.status, step(back).state, standing.open? ]
    assert_includes step(back).message, "O registro do Brain 2 em Codex continua guardado aqui: #{words(:why, :another)}."
    assert_equal before[".hermes/config.yaml"], home[".hermes/config.yaml"], "the others are back"
  end

  test "says nothing of an agent that only another Brain 3 connected and that has nothing of Brain 2's" do
    write ".cursor/mcp.json", "{}"
    another_brain_takes "cursor"
    Harness.find_by!(slug: "cursor").destroy!
    theirs = read(".cursor/mcp.json")

    assert_not_includes plan.lines.map(&:to_s).join, "Cursor"
    assert_equal "feito", step(switch!).state
    assert_empty standing.left
    assert_equal theirs, read(".cursor/mcp.json")
  end

  test "what to do is not cut from the step's short text, with three agents that another Brain took" do
    switch!
    %w[ claude-code codex hermes ].each { another_brain_takes it }
    said = step(go_back!).message
    assert_equal 3, said.scan(words(:why, :another)).size
    assert said.end_with?(I18n.t("brain2_switch.agents.mend")), said
  end

  test "says before his yes what goes, who is left with no Brain, and that an open agent has to be closed" do
    said = plan.lines.map(&:to_s)
    [ "Em 3 agentes, este Brain passa a se chamar “brain”, em vez de “brain3”.", "“Claude Code”, “Codex”, “Hermes”", "Sai de 4 agentes o registro do Brain 2, guardado à parte.",
      "1 deles não está conectado a este Brain, e fica sem nenhum até você conectá-lo em Agentes.", "“Cursor”", "O app passa a se chamar “Brain”, em vez de “Brain 3”, nas mensagens dele. É o mesmo app, com os mesmos dados." ].each { |line| assert_includes said.map(&:strip), line }
    assert said.any? { it.start_with?("Feche esses agentes") }
    assert_equal @as_before, home, "and nothing is written"
    assert_match(/O deste Brain também escreve/, plan.warning.to_s)
    acting_as(:owner) { connected.each(&:disconnect) }
    CONFIGS.except("cursor").each_value { path(it).delete }
    assert_includes plan.lines.map(&:to_s), "Ele não está conectado a este Brain, e fica sem nenhum até você conectá-lo em Agentes."
    assert_nil plan.warning, "with no name that changes there is nothing to warn of"

    path(".cursor/mcp.json").delete
    assert_includes plan.lines.map(&:to_s), "Nenhum agente deste computador muda."
  end

  test "an agent that came to read Brain 2 after his yes waits for the next one" do
    write ".cursor/mcp.json", "{}"
    run = start_switch
    write ".cursor/mcp.json", @as_before[".cursor/mcp.json"].first
    switch!(run)

    assert_equal "Cursor ficou como estava: ele mudou depois do seu sim.", step(run).message
    assert_equal [ @as_before[".cursor/mcp.json"].first, [ "Cursor" ] ], [ read(".cursor/mcp.json"), standing.waiting.map { it.place.name } ]
    assert_predicate standing, :incomplete?
    switch!
    assert_equal [ false, 1 ], [ standing.incomplete?, Brain2::Aside.place.children.size ], "in the same journal"
    go_back!
    assert_same_home @as_before
  end

  test "who switched before this part completes it, and the way back covers both" do
    switch_as_part_a
    assert_equal [ "alone", true, %w[ brain3 brain3 brain3 ], "brain3" ], [ standing.state, standing.incomplete?, names, Harness.server_name ]

    assert_equal "concluido", switch!.status
    assert_equal [ "alone", false, %w[ brain brain brain ], 1 ], [ standing.state, standing.incomplete?, names, Brain2::Aside.place.children.size ]
    go_back!
    assert_equal [ @as_before, @machine.picture[:files].size ], [ home, 3 ]
  end

  test "who switched before this part goes back without completing it" do
    switch_as_part_a
    assert_equal "concluido", go_back!.status
    assert_equal [ @as_before, "returned" ], [ home, standing.state ]
  end

  test "an agent connected after the switch is brain, and goes back too" do
    switch!
    connect_agent "cursor"
    assert_equal "brain", harness("cursor").server_name
    go_back!
    data = JSON.parse(read(".cursor/mcp.json"))["mcpServers"]
    assert_equal [ %w[ brain brain3 ], @link.to_s ], [ data.keys.sort, data["brain"]["command"] ]
    assert_equal @as_before.except(".cursor/mcp.json"), home.slice(*@as_before.keys).except(".cursor/mcp.json")
  end

  test "an agent is reached by the name its own config has, whatever Brain is called now" do
    switch!
    write ".claude.json", JSON.pretty_generate(JSON.parse(@as_before[".claude.json"].first).tap { it["mcpServers"].delete("brain") })
    harness("claude-code").move_skill(from: "brain", to: "brain3")
    assert_equal %w[ brain brain3 ], [ Harness.server_name, harness("claude-code").server_name ]
    assert_equal [ "Claude Code" ], standing.waiting.map { it.place.name }

    connected.each { |one| acting_as(:owner) { one.disconnect } }
    assert_empty home.keys.grep(%r{skills/brain}), "Desconectar takes the skill of either name"
  end

  test "after the switch one with a brain of somebody else's connects as brain3" do
    switch!
    write ".cursor/mcp.json", JSON.generate("mcpServers" => { "brain" => { "command" => "outro" } })
    connect_agent "cursor"
    assert_equal [ "brain3", "outro" ], [ harness("cursor").server_name, JSON.parse(read(".cursor/mcp.json")).dig("mcpServers", "brain", "command") ]
    assert path(".cursor/skills/brain3/SKILL.md").file?
  end

  test "an agent with a config folder of its own goes and comes back, and is said apart" do
    folder = path("conta-demo").tap(&:mkpath)
    acting_as(:owner) { harness("claude-code").change_config_folder(folder.to_s, url: ConnectedAgent::URL) }
    perform_enqueued_jobs
    before = home
    assert_includes plan.lines.map(&:to_s).join, "Claude Code, na pasta de config que você deu"
    switch!
    assert_equal [ "brain", %w[ brain ] ], [ harness("claude-code").server_name, JSON.parse(read("conta-demo/.claude.json"))["mcpServers"].keys ]
    assert_in_order
    go_back!
    assert_equal before, home
  end

  test "on the way back what is in the place of Brain 2's entry stays, and is said" do
    switch!
    write ".cursor/mcp.json", JSON.generate("mcpServers" => { "brain" => { "command" => "outro" } })
    write ".codex/config.toml", read(".codex/config.toml").sub("[mcp_servers.brain]\n", "[mcp_servers.brain]\nstartup_timeout_sec = 9\n")
    path(".hermes").rename(path("longe"))
    left = [ read(".cursor/mcp.json"), read(".codex/config.toml") ]
    run = go_back!

    assert_equal [ "concluido", "aviso" ], [ run.status, step(run).state ]
    { "Cursor" => :occupied, "Codex" => :changed, "Hermes" => :gone }.each { |agent, why| assert_includes step(run).message, "O registro do Brain 2 em #{agent} continua guardado aqui: #{words(:why, why)}." }
    assert step(run).message.end_with?(I18n.t("brain2_switch.agents.mend")), "what to do is not cut from the end of a step's short text"
    assert_equal left, [ read(".cursor/mcp.json"), read(".codex/config.toml") ]
    assert_not path(".hermes").exist?, "the folder of an agent that left is not made again"
    assert_equal [ "returned_short", { "agents" => 3 } ], standing.then { [ it.state, it.lost ] }
  end

  test "one whose file does not read holds the way back open, with everything else back, until it does" do
    switch!
    bytes = read(".cursor/mcp.json")
    write ".cursor/mcp.json", "{"
    write ".hermes/config.yaml", "mcp_servers: [\n"
    run = go_back!
    assert_equal [ "falhou", "agents" ], [ run.status, run.steps.find(&:failed?).key ]
    assert_match(/em Cursor continua guardado aqui.*em Hermes continua guardado aqui/, step(run).message)
    assert_equal [ %w[ brain3 brain3 ], true, "brain3" ], [ names.first(2), Brain2::Aside.current.open?, Harness.server_name ]
    assert_equal 3, @machine.picture[:files].size

    write ".cursor/mcp.json", bytes
    write ".hermes/config.yaml", @as_before[".hermes/config.yaml"].first
    acting_as(:owner) { Preference.current.change_auto_sync(enabled: true, prov: "declarado", source: "painel") }
    acting_as(:owner) { on_a_mac { run.retry } }
    assert_equal "concluido", go_back!(run).status
    assert_equal [ false, I18n.t("brain2_switch.notes.quiet_again") ], [ AutoSync::Settings.current.enabled?, step(run).message ], "never two, days later too"
    assert_same_home @as_before
  end

  test "one whose skill alone does not move stops the way back, and is not said to have its entry kept" do
    switch!
    skills = path(".claude/skills").tap { it.chmod(0o500) }
    run = go_back!
    assert_equal [ "falhou", "Claude Code ficou como estava: #{words(:why, :skill_stays)}." ], [ run.status, step(run).message ]
    assert_equal @as_before[".claude.json"], home[".claude.json"]

    skills.chmod(0o755)
    assert_equal "concluido", go_back!.status
    assert_same_home @as_before
  ensure
    skills&.chmod(0o755)
  end

  test "an agent nobody connected and the switch never touched does not hold the way back" do
    write ".cursor/mcp.json", "{"
    switch!
    assert_equal "concluido", go_back!.status
  end

  test "reads a file again when its open agent writes it meanwhile, and gives up in words" do
    run = start_switch
    write_beside(".claude.json", times: 1)
    switch!(run)
    assert_equal [ "brain", 1 ], [ harness("claude-code").server_name, JSON.parse(read(".claude.json"))["beside"] ]

    go_back!
    run = start_switch
    write_beside(".claude.json", times: 1) { |data| data["mcpServers"]["brain"] = { "command" => "/usr/bin/pao", "args" => [ "mcp" ] } }
    switch!(run)
    assert_equal [ "brain3", "/usr/bin/pao" ], [ harness("claude-code").server_name, JSON.parse(read(".claude.json"))["mcpServers"]["brain"]["command"] ], "judged on the text it changes"
    assert_match(/Claude Code ficou como estava: há nele um servidor chamado “brain”/, step(run).message)

    write ".claude.json", @as_before[".claude.json"].first
    switch!
    write_beside(".claude.json", times: 9)
    back = go_back!
    assert_equal [ "falhou", "brain" ], [ back.status, harness("claude-code").server_name ]
  end

  test "a restricted run allows Brain's tools by the name of now, and a rule he gave by the other name" do
    @harness_machine.install_program("claude-code")
    @harness_machine.install_program("hermes")
    harness("claude-code").rules_file.write(%w[ Read mcp__brain3__brain_tasks mcp__forno__get ])
    run = ->(kind) { Harness::Restriction.new(harness(kind), prompt: "x", url: ConnectedAgent::URL, work_dir: @harness_machine.work_dir) }
    { switch!: "brain", go_back!: "brain3" }.each do |job, name|
      send(job)
      claude = run.("claude-code").tap(&:write_config)
      assert_equal [ name ], JSON.parse(File.read(claude.config_path))["mcpServers"].keys
      assert_equal [ name, "forno" ], claude.allowed_tools.filter_map { it[/\Amcp__(.+?)__/, 1] }.uniq
      assert_equal %W[ Read mcp__#{name}__brain_tasks mcp__forno__get ], claude.allowed_tools.last(3)
      assert_includes run.("hermes").argv, "mcp-#{name}"
    end
    write ".hermes/config.yaml", "mcp_servers:\n  brain3:\n    command: outro\n"
    assert_equal :probe_foreign, assert_raises(Harness::Refused) { run.("hermes").argv }.reason
    %w[ mcp__brain__process mcp__brain3__process MCP__Brain__get ].each { |tool| assert_match Harness::Restriction::BRAIN_TOOLS, tool }
  end

  test "Conectar, Testar and Desconectar never work beside either job, both ways round" do
    seen = plan
    queue(Harness::Connectable::RUN_KINDS.first) do
      assert_equal I18n.t("brain2_switch.refusals.connecting"), assert_raises(Brain::Error::Validation) { acting_as(:owner) { Brain2::Switch.start(seen) } }.message
    end
    Brain2::Switch::KINDS.each do |kind|
      queue(kind) do
        claude, url = harness("claude-code"), ConnectedAgent::URL
        [ -> { claude.disconnect }, -> { claude.start_test(url:) }, -> { claude.change_config_folder("", url:).then { claude.disconnect } }, -> { Harness.of("cursor").connect(scopes: %w[ read ], url:) } ].each do |act|
          assert_equal I18n.t("harnesses.refusals.switching"), assert_raises(Brain::Error::Validation) { acting_as(:owner, &act) }.message
        end
      end
    end
    assert_same_home @as_before
  end

  test "Desinstalar keeps the data folder while only an agent's entry is in it" do
    @machine.agents.children.each(&:delete)
    @machine.loaded.clear
    @machine.crontab = nil
    switch!
    assert_equal [ [], [], true ], Brain2::Aside.current.then { [ it.services, it.lines, it.keeps? ] }
  end

  private
    # Two homes, told apart by the files that differ and no byte of them.
    def assert_same_home(expected, message = nil)
      now = home
      assert_equal [], (expected.keys | now.keys).reject { expected[it] == now[it] }, message
    end

    # The copy of this Brain has its own tests (Brain2::SwitchTest).
    def start_switch = super.tap { skip_the_copy(it) }

    # A database restored from before any of them was connected.
    def forget_the_agents
      AccessToken.where(harness: Harness.where(slug: CONNECTED)).delete_all
      Harness.where(slug: CONNECTED).delete_all
    end

    def words(kind, reason) = I18n.t(reason, scope: [ "brain2_switch.agents", kind ])
    def way_back = on_a_mac { acting_as(:owner) { Brain2::Switch.way_back } }
    def returns = Event.where(action: "run_brain2_put_back").order(:id)
    # As the Conectar of a Brain 3 in another data folder of this computer leaves the agent's files.
    def another_brain_takes(kind)
      here, @health_machine.data_dir = @health_machine.data_dir, @workspace.join("outro-brain").tap(&:mkpath)
      connect_agent(kind, url: "http://127.0.0.1:3901")
    ensure
      @health_machine.data_dir = here
    end

    def claude = home.select { |file, _| file.start_with?(".claude") }
    def names = CONNECTED.map { harness(it).server_name }
    def connected = CONNECTED.map { harness(it) }
    def harness(kind) = Harness.find_by!(slug: kind)
    def skills(name) = %w[ .claude .codex .hermes ].map { path(it).join("skills", name) }
    def step(run) = run.steps.find_by!(key: "agents")
    def plan = on_a_mac { acting_as(:owner) { Brain2::Switch.plan } }
    def resume(run) = on_a_mac { acting_as(:owner) { assert run.resume } }

    def path(relative) = Pathname(@harness_machine.root).join(relative)
    def read(relative) = path(relative).read
    def write(relative, text) = path(relative).tap { it.dirname.mkpath }.binwrite(text)
    def journal = Brain2::Aside.place.join("0001/journal.json")

    # His home but Brain 2's services and the programs' tokens, which no job of these changes.
    def home = @harness_machine.tree.reject { |file, _| file.start_with?("Library") }

    def keep_home
      @as_before = home
      @kept_home = @workspace.join("casa").tap { FileUtils.rm_rf(it) }.tap { |place| FileUtils.cp_r("#{@harness_machine.root}/.", place.tap(&:mkpath), preserve: true) }
    end

    # One agent that is connected and one that is not are enough to cut every move.
    def claude_and_cursor
      acting_as(:owner) { %w[ codex hermes ].each { harness(it).disconnect } }
      %w[ .codex .hermes ].each { FileUtils.rm_rf(path(it)) }
      keep_home
    end

    # The home as it was before the first switch.
    def anew
      FileUtils.rm_rf(Dir.glob("#{@harness_machine.root}/{*,.*}").reject { File.basename(it).in?(%w[ . .. Library ]) })
      Dir.children(@kept_home).without("Library").each { FileUtils.cp_r(@kept_home.join(it), @harness_machine.root, preserve: true) }
    end

    # Brain 2 set aside and the job over, as part a left it.
    def switch_as_part_a
      switch!
      data = JSON.parse(journal.read)
      anew
      journal.write(JSON.generate(data.except("agents", "agents_at")))
    end

    # Its open agent writes its own config right before Brain's next writes there.
    def write_beside(file, times:, &change)
      wrote = 0
      watch = lambda do |_, to|
        write(file, JSON.pretty_generate(JSON.parse(read(file)).merge("beside" => (wrote += 1) * times).tap(&change || :itself))) if to.to_s.include?(File.basename(file)) && wrote < times
        just_before(File, :chmod, &watch) if wrote < times
      end
      just_before(File, :chmod, &watch)
    end

    def assert_in_order(message = nil)
      connected.select(&:connected?).each { |one| assert_equal [ [], nil ], [ one.drift, one.probe(url: ConnectedAgent::URL).then { nil } ], [ message, one.name ].compact.join(": ") }
    end
end

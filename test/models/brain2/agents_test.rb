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
    assert_equal "concluido", go_back!.status
    assert_same_home @as_before
  end

  test "keeps Brain 2's own entry alone, for him alone, and tells nobody what is in the files" do
    log = StringIO.new
    was, Rails.logger = Rails.logger, ActiveSupport::Logger.new(log)
    write ".codex/config.toml", read(".codex/config.toml") + "[mcp_servers.brain3.x]\n" # Brain's own, changed by hand: it is left, and said
    said = plan.lines.map(&:to_s).join + JSON.generate(plan.to_h)
    run = switch!
    kept = Brain2::Aside.place.glob("**/*").select(&:file?)

    assert_equal "aviso", step(run).state
    assert kept.any? { it.read.include?("/opt/homebrew/bin/brain") }
    kept.each { |file| assert_equal [ 0o600, 0o700, false ], [ file.stat.mode & 0o777, file.dirname.stat.mode & 0o777, file.read.include?(OF_ANOTHER_PROGRAM) ], file.basename.to_s }
    assert_not_includes [ said, log.string, Event.all.to_json, Run.all.to_json, run.steps.to_json ].join, OF_ANOTHER_PROGRAM
    assert_equal [ { "agents" => 3, "lines" => 1, "services" => 3 } ], Event.where(action: "run_brain2_set_aside").map(&:particulars)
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

  test "says before his yes what goes, who is left with no Brain, and that an open agent has to be closed" do
    said = plan.lines.map(&:to_s)
    [ "Em 3 agentes, este Brain passa a se chamar “brain”, em vez de “brain3”.", "“Claude Code”, “Codex”, “Hermes”", "Sai de 4 agentes o registro do Brain 2, guardado à parte.",
      "1 deles não está conectado a este Brain, e fica sem nenhum até você conectá-lo em Agentes.", "“Cursor”", "O nome do app não muda." ].each { |line| assert_includes said.map(&:strip), line }
    assert said.any? { it.start_with?("Feche esses agentes") }
    assert_equal @as_before, home, "and nothing is written"

    CONFIGS.each_value { path(it).delete }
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
    { "Cursor" => :occupied, "Codex" => :changed, "Hermes" => :gone }.each { |agent, why| assert_includes step(run).message, "#{agent} ficou como estava: #{I18n.t(why, scope: "brain2_switch.agents.why")}." }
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
    assert_match(/Cursor ficou como estava.*Hermes ficou como estava/, step(run).message)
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

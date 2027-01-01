require "test_helper"
require_relative "../support/switching"

# The drill of the whole switch from Brain 2 (P9-03d, spec/09 §4, C-07, H-02), by his presses on the pages, on a scratch computer with a Brain 2 of the
# bakery's, two agents and the fake memory server: the import, its report, the switch, some days with Brain 3, the way back, and the switch once more.
# Everything of Brain 2's is compared by its sums, and nothing done here is lost. The cuts and the odd cases are in test/models/brain2.
class ImportSwitchDrillTest < ActionDispatch::IntegrationTest
  include Switching, GateLines, ConnectedAgent, QuietWatchMachine

  IMPORT = "/configuracoes/instancia/importar"
  SWITCH = "#{IMPORT}/troca"
  MEMORY = "/configuracoes/memoria/reconstrucao"
  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1#{SWITCH}" }.freeze

  setup do
    get dev_session_path
    acting_as(:owner) { Extension.turn_on("hindsight") }
    @memory = FakeHindsight.new
    stub_request(:any, %r{\Ahttp://127\.0\.0\.1:8890/}).to_rack(@memory)
    MemorySetup.current.update!(mode: "full", providers: { "llm" => "anthropic" })
    Credential.create!(key: "memory.llm", value: "chave-demo-0904") # secret-scan: allow
    # The watch looks as each job of the memory ends: this server is up, and was made as he set it.
    Memory::Runtime.machine.installed!.answer(/ compose .* ps /, %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"running","Health":"healthy"}))
    Memory::Runtime.new.state.update(made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json)
    in_home(".claude.json").write(JSON.pretty_generate("mcpServers" => { "forno" => { "command" => "forno" }, "brain" => { "type" => "stdio", "command" => @brain2.join("brain").to_s, "args" => [ "mcp" ], "env" => {} } }) + "\n")
    in_home(".codex").mkpath
    in_home(".codex/config.toml").write("model = \"o4\"\n\n[mcp_servers.brain]\ncommand = #{@brain2.join("brain").to_s.to_json}\nargs = [\"mcp\"]\n\n[mcp_servers.forno]\ncommand = \"forno\"\n")
  end

  test "import, report, switch, days with Brain 3, the way back and the switch once more: Brain 2 is as it was, and nothing of here is lost" do
    say_yes_to_the_llm
    folder = picture_of(@brain2)

    act(:post, IMPORT, brain2_folder: @brain2.to_s)
    get "#{IMPORT}/relatorio"
    assert_select "[data-import-verdict]", text: /Os registros batem/
    feed
    assert_empty @memory.llm_reads, "his first yes was to a cost with none of this in it"
    %w[ claude-code codex ].each { connect_agent(it) }
    was = sums
    imported = records

    there = act(:post, SWITCH)
    assert_equal %w[ feito feito feito feito aviso feito ], there.steps.map(&:state), there.steps.filter_map(&:message).to_s
    switched = sums
    assert_equal [ 3, 0, "brain", "brain", "Brain" ], [ was, switched ].map { |now| now.keys.grep(/LaunchAgents\/.*segundo-cerebro/).size } + names
    assert_not_includes switched["crontab"], "segundo-cerebro"
    assert_equal [ 1, 1, 0 ], [ copies, told("set_aside"), told("put_back") ], "a copy of this Brain is in his folder, and Histórico has the switch"
    assert_empty @memory.llm_reads
    page "alone"
    assert_select "[data-switch-memory=waits] + a[href='/configuracoes/memoria#memory-bancos']", text: "Abrir Memória"

    say_yes_to_the_llm
    page "alone"
    assert_select "[data-switch-memory]", 0
    use_brain3
    feed
    read, kept, lived = @memory.llm_reads.dup, @memory.banks["brain"][:documents].dup, records
    assert_includes read, "DEC-0002"

    back = act(:delete, SWITCH)
    assert_equal %w[ feito feito feito feito feito ], back.steps.map(&:state), back.steps.filter_map(&:message).to_s
    assert_equal [ 1, 1, 1 ], [ copies, told("set_aside"), told("put_back") ]
    assert_equal was, sums, "routines, crontab, agents, icons and the command, byte for byte"
    assert_equal [ "brain3", "brain3", "Brain 3" ], names
    assert_not AutoSync::Settings.current.enabled?
    page "returned"
    assert_equal [ lived, read, kept ], [ records, @memory.llm_reads, @memory.banks["brain"][:documents] ], "what was done here, the memory with it, and not one more reading"
    assert_operator lived.values.flatten.size, :>, imported.values.flatten.size

    again = act(:post, SWITCH)
    assert_equal %w[ feito ] * 6, again.steps.map(&:state), again.steps.filter_map(&:message).to_s
    feed
    assert_equal [ switched, lived, read ], [ sums, records, @memory.llm_reads ], "the same switch, and nothing paid twice"
    act(:delete, SWITCH)
    assert_equal [ was, folder ], [ sums, picture_of(@brain2) ], "and Brain 2's folder was never written, nor its times"
  end

  private
    # The press, the gate he reads, his yes with its ticket, and the job.
    def act(verb, path, **params)
      on_a_mac do
        public_send(verb, path, params:, headers: STREAM)
        assert_response :unprocessable_content
        ticket = css_select("input[name='gate[ticket]']").first["value"]
        assert_no_difference(-> { Event.count }) { gate_lines_shown.each { assert_no_match(/translation missing|%\{/i, it) } }
        public_send(verb, path, params: { **params, gate: { ticket: } }, headers: STREAM)
        assert_response :redirect
        Run.last.tap(&:execute_now).reload.tap { assert_predicate it, :succeeded?, it.steps.filter_map(&:message).to_s }
      end
    end

    # On Memória: the cost, then the rebuild, whose gate says it again.
    def say_yes_to_the_llm
      get MEMORY
      act(:post, MEMORY, digest: css_select("input[name=digest]").first["value"])
      feed
    end

    # As the memory's own job does, until the server has it all.
    def feed = 2.times { Current.set(presence: "system") { Memory::Sync.new.run } }

    def use_brain3
      acting_as(:owner) do
        Task.find_by!(code: "TASK-0001").close(how: "Orçamento aprovado")
        Task.open(title: "Provar a massa nova")
        Decision.create!(code: "DEC-0002", title: "Assar o pão às cinco", decided_on: Date.new(2026, 12, 20))
        Preference.current.change_auto_sync(enabled: true)
      end
    end

    def page(state)
      on_a_mac { get SWITCH }
      assert_select "[data-switch-standing=#{state}]"
      assert_no_broken_text
    end

    # Everything of this computer's that either Brain changes, by the sum of each file and its mode.
    def sums
      files = @harness_machine.tree.transform_values { |bytes, mode| bytes == :folder ? :folder : [ Digest::SHA256.hexdigest(bytes), mode ] }
      { **files, "loaded" => @machine.loaded.sort, "crontab" => @machine.crontab, "links" => @machine.names.select { |_, what| what.is_a?(String) } }
    end

    # The copies in his folder, each with its database, and how many times Histórico has the act.
    def copies = Pathname(folder.path).glob("**/*.sqlite3").size
    def told(act) = Event.where(action: "run_brain2_#{act}").count

    def names = [ *Harness.order(:slug).map(&:server_name), Brain::AppName.at(@health_machine.data_dir) ]
    def records = [ Task, Decision, Win, Original, Artifact, Person, Goal ].to_h { |model| [ model.name, model.order(:id).map { it.attributes.except("updated_at") } ] }
    def in_home(path) = Pathname(@harness_machine.root).join(path)
end

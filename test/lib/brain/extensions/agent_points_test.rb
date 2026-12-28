require "test_helper"

# The agent and service points an extension registers (P4-12, spec/11 §3): its skill from one file of its own, its
# resource at its own address, the kind it adds to Fontes, its export kind, its routine of the round with the words of
# its step. Each key is taken once; nothing of the Core's or another extension's is taken; a class or an address is
# always the extension's own.
class Brain::Extensions::AgentPointsTest < ActiveSupport::TestCase
  ROOT = Rails.root.join("test/fixtures/files/extensions")
  WORDS = { label: "batches.sources.balcao.label", target_hint: "batches.sources.balcao.target_hint", sample: "batches.sources.balcao.sample" }.freeze

  setup do
    @registry = Brain::Extensions::Registry.new
    @points = points_for("batches", root: ROOT.join("batches"))
  end

  test "registers the skill from the extension's own file, and never takes the Core's or another extension's name" do
    @points.skill :oven

    prompt = @registry.entries(:skill).sole
    assert_equal "batches", prompt.extension
    assert_equal "oven", prompt.attributes[:prompt].name
    assert_equal "Lê o forno e a prateleira de fornadas do dia, e registra uma fornada nova.", prompt.attributes[:prompt].description
    assert_equal "O que você quer com o forno?", prompt.attributes[:prompt].argument
    assert_includes prompt.attributes[:prompt].body, "`brain_batches` com a ação `list`"

    assert_refused(:name_taken) { @points.skill :dump }
    assert_refused(:point_invalid) { @points.skill :forno }
    assert_refused(:point_invalid) { @points.skill :padaria }
    assert_refused(:point_taken) { @points.skill :oven }
  end

  test "registers the resource at its own address, which the Core's and another extension's are not" do
    @points.resource :notas, uri: "brain://batches/notas", description: "batches.resources.notas", read: "Batches::Notes"

    entry = @registry.entries(:resource).sole
    assert_equal [ "batches", "brain://batches/notas", "Batches::Notes" ], [ entry.extension, entry.attributes[:uri], entry.attributes[:read] ]

    assert_refused(:uri_taken) { @points.resource :contrato, uri: "brain://contract", description: "batches.resources.notas", read: "Batches::Notes" }
    rubric = points_for("opportunities")
    rubric.resource :rubric_ice, uri: "brain://rubric/ice", description: "opportunities.resources.rubric_ice", read: "Opportunities::Rubric"
    assert_refused(:uri_taken) do
      @points.resource :rubrica, uri: "brain://rubric/ice", description: "batches.resources.notas", read: "Batches::Notes"
    end
    assert_refused(:point_invalid) do
      @points.resource :originais, uri: "brain://batches/../../originals", description: "batches.resources.notas", read: "Batches::Notes"
    end
    assert_refused(:point_invalid) do
      @points.resource :originais, uri: "brain://batches/originais", description: "os originais da padaria", read: "Batches::Notes"
    end
    assert_refused(:point_invalid) do
      @points.resource :originais, uri: "brain://batches/originais", description: "batches.resources.notas", read: "Original::Text"
    end
  end

  test "registers the kind it adds to Fontes: its words, each agent's read tools, how it is read and a signal of the closed list" do
    source_kind "forno-log", read_tools: { "claude-code": %w[ mcp__claude_ai_Forno__list_events ] }, write_tools: %w[ create_event forno-acende ],
      signal: "meeting_happened", on_change: true, quiet: true

    kind = @registry.entries(:source_kind).sole
    assert_equal [ "batches", "forno-log" ], [ kind.extension, kind.key ]
    assert_equal({ **WORDS, read_tools: { "claude-code" => %w[ mcp__claude_ai_Forno__list_events ] }, write_tools: %w[ create_event forno-acende ],
      signal: "meeting_happened", on_change: true, quiet: true },
      kind.attributes)
    source_kind :forno_log
    assert_equal [ {}, [], nil, false, false ], @registry.entries(:source_kind).last.attributes.values_at(:read_tools, :write_tools, :signal, :on_change, :quiet)

    assert_refused(:point_taken) { source_kind "forno-log" }
    assert_refused(:point_taken) { points_for("rolls").source_kind "forno-log", **WORDS }
  end

  test "refuses a source kind with a name out of shape, without its words, or read in a way there is none" do
    [ "Forno", "forno-", "-forno", "forno--log", "forno log", "forno.log", "f" * 41, "" ].each do |key|
      assert_refused(:point_invalid, key.inspect) { source_kind key }
    end
    [ { signal: "o forno apitou" }, { on_change: "sim" }, { quiet: nil }, { label: "Forno" }, { target_hint: nil }, { sample: "" },
      { read_tools: %w[ forno_read ] }, { read_tools: { "claude-code" => "forno_read" } }, { read_tools: { "claude-code" => %w[ ler ler ] } } ].each do |wrong|
      assert_refused(:point_invalid, wrong.inspect) { source_kind :forno_log, **wrong }
    end
    assert_empty @registry.entries(:source_kind)
  end

  test "refuses a source kind's tool that does anything but read, wherever the word stands and however it is joined" do
    %w[ send_message trash_thread createEvent slack_send_message_draft reply label_thread copy_file SEND_MESSAGE exec drop_table upsert_row
      push commit transfer reset get_and_label search_and_copy run_query list-then-purge getThreadAndMark get__delete list_everything_sql
      thread everything ].each do |tool|
      assert_refused(:read_tool_writes, tool) { source_kind :forno_log, read_tools: { "claude-code" => [ "mcp__claude_ai_Forno__#{tool}" ] } }
    end
    assert_empty @registry.entries(:source_kind)
  end

  test "tells the tool that reads whatever address it is given from the one that reads what is in its connector" do
    %w[ fetch get download read view show web_fetch fetch_url readUrl search_web get_website browser_view fetch-http ].each do |tool|
      assert Brain::Extensions::ReadTool.anywhere?("mcp__web__#{tool}"), tool
    end
    %w[ get_thread search_threads search list_events download_file_content getJiraIssue getConfluencePage slack_read_channel query_granola_meetings ].each do |tool|
      assert_not Brain::Extensions::ReadTool.anywhere?("mcp__web__#{tool}"), tool
    end
  end

  test "refuses, on the list of what writes, a name that reads, one with its server, a pattern, one of Brain's and a list that is not one" do
    [ "get_thread", "mcp__claude_ai_Forno__create_event", "mcp__*", "*", "create_*", "brain_tasks", "Brain_Tasks", "create event", "create_event\n", "", nil, 7,
      *BrainMcp::Group::READ_TOOLS, "Process" ].each do |tool|
      assert_refused(:write_tool_invalid, tool.inspect) { source_kind :forno_log, write_tools: [ tool ] }
    end
    [ nil, "create_event", { "claude-code" => %w[ create_event ] }, %w[ create_event create_event ] ].each do |wrong|
      assert_refused(:point_invalid, wrong.inspect) { source_kind :forno_log, write_tools: wrong }
    end
    assert_empty @registry.entries(:source_kind)
  end

  test "refuses, for every agent, a tool that is no connector's, a whole server, one of Brain's in any case, and an agent it does not know" do
    [ "Bash", "PowerShell", "Task", "KillShell", "Read", "WebFetch", "read_file", "search_files", "web_search", "mcp__claude_ai_Gmail",
      "mcp__claude_ai_Gmail__", "mcp____get_thread", "mcp__a___get_thread", "MCP__Forno__get_thread", "mcp_forno_get_thread", "", "ler tudo", "Bash(ls)",
      "mcp__forno__*", "mcp__forno__get_thread\n", 7 ].product(Harness::Agent::ALL.keys).each do |tool, agent|
      assert_refused(:read_tool_invalid, "#{agent} #{tool.inspect}") { source_kind :forno_log, read_tools: { agent => [ tool ] } }
    end
    %w[ mcp__brain3__brain_query MCP__Brain3__Brain_Query mcp__outro__BRAIN_query ].each do |tool|
      assert_refused(:read_tool_brain, tool) { source_kind :forno_log, read_tools: { "claude-code" => [ tool ] } }
    end
    assert_refused(:read_tool_agent) { source_kind :forno_log, read_tools: { "forno-code" => %w[ mcp__forno__read_notes ] } }
    assert_empty @registry.entries(:source_kind)
  end

  test "takes the tools that read, whatever their server is called: Google's, and those P4-13c names" do
    tools = %w[ Gmail__search_threads Gmail__get_thread Google_Calendar__list_events Google_Drive__search_files Google_Drive__get_file_metadata
      Google_Drive__download_file_content Google_Docs__read_doc Slack__slack_read_channel Slack__slack_read_thread Slack__slack_search_public
      Atlassian__getAccessibleAtlassianResources Atlassian__searchJiraIssuesUsingJql Atlassian__getJiraIssue Granola__search_meetings
      Granola__get_meetings Granola__get_meeting_transcript ].map { "mcp__claude_ai_#{it}" } + %w[ mcp__post-office__get_letter ]

    source_kind :forno_log, read_tools: { "claude-code" => tools, "hermes" => tools }
    assert_equal [ tools, tools ], @registry.entries(:source_kind).sole.attributes[:read_tools].values_at("claude-code", "hermes")
  end

  test "registers the export kind with a builder of its own" do
    @points.export_kind :prateleira, label: "batches.exports.prateleira", build: "Batches::ShelfExport"

    kind = @registry.entries(:export_kind).sole
    assert_equal [ "batches", "batches.exports.prateleira", "Batches::ShelfExport" ],
      [ kind.extension, kind.attributes[:label], kind.attributes[:build] ]

    assert_refused(:point_invalid) { @points.export_kind :bolo, label: "batches.exports.prateleira", build: "Exports::Builder" }
    assert_refused(:point_invalid) { @points.export_kind :bolo, label: "batches.exports.prateleira", build: "Task" }

    assert_refused(:point_taken) { @points.export_kind :prateleira, label: "batches.exports.prateleira", build: "Batches::ShelfExport" }
    assert_refused(:point_taken) { points_for("rolls").export_kind :prateleira, label: "rolls.exports.prateleira", build: "Rolls::Export" }
  end

  test "registers a routine of the round and an on-demand one, and never lets an engine register a door" do
    rolls = points_for("rolls", manifest: { "routines" => [ { "name" => "sovar", "in" => "auto_sync" } ] })
    rolls.routine :sovar, with: "Rolls::Knead", command: "rolls.sovar"

    on_demand = points_for("massas", manifest: { "routines" => [ { "name" => "descansar" } ] })
    on_demand.routine :descansar, with: "Massas::Rest", command: "massas.descansar"

    assert_equal [ [ "Rolls::Knead", "rolls.sovar" ], [ "Massas::Rest", "massas.descansar" ] ],
      @registry.entries(:routine).map { it.attributes.values_at(:with, :command) }
    assert_refused(:point_invalid) { rolls.routine :peneirar, with: "Rolls::Sift", command: "rolls.peneirar" }

    assert_refused(:point_invalid) { @points.door :batch_board, via: "agent", tools: %w[ board_post ] }
    assert_empty @registry.entries(:door)
  end

  private
    def points_for(name, manifest: {}, root: nil)
      manifest = { "name" => name, "version" => "1.0.0", "requires_brain" => ">=3.0 <4" }.merge(manifest.stringify_keys)
      Brain::Extensions::Points.new(@registry, @registry.add(Brain::Extensions::Manifest.parse(manifest)), root:)
    end

    def source_kind(key, **with) = @points.source_kind(key, **WORDS, **with)

    def assert_refused(reason, what = nil, &)
      error = assert_raises(Brain::Extensions::Refused, *what, &)
      assert_equal reason, error.reason, what
      assert_no_match(/translation missing/i, error.message)
      error
    end
end

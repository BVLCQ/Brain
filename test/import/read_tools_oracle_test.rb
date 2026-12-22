require "test_helper"
require "json"
require_relative "import_test_helper"

# Brain 2's read tools on the same data (spec/03 §7 "Read tools", F-05, P4-04): the pinned Brain 2 checkout answers its
# own MCP read tools on its demo and on the generated instances (test/import/oracle/mcp_outputs.py, the server's own
# functions), Brain imports the same folder and answers the same calls, and every output matches but for the differences
# test/import/allowed_differences.yml lists with their reasons: per tool, `missing` and `extra` keys and the `values` whose
# content may differ. One rule holds everywhere and is listed in the file's head: an absent text is "" in Brain 2 and
# null in Brain (so a key Brain 2 left out for an absent text may be there, blank); a vault path is read as the original
# it names. A refusal is compared as a refusal (F-06's shape against Brain 2's `erro`), a search by the hits both indexes
# hold. Like the other oracle tests, it runs where the pinned checkout is and skips elsewhere, saying so.
class ReadToolsOracleTest < ActiveSupport::TestCase
  include ImportTestHelper

  ALLOWED = Rails.root.join("test/import/allowed_differences.yml")

  SEEDS = 1..10
  EVENTS = "110"

  # The kinds both indexes hold, so a search is compared over them (allowed_differences: read-tools-search).
  CORE_KINDS = %w[ ação decisão entrega pessoa artefato ].freeze

  # What Brain 2's str() printed and Brain's own rendering do not: a value is written each language's way.
  BLANKS = [ nil, "" ].freeze

  test "answers Brain 2's demo as its MCP server did, but for the allowed differences" do
    brain2 = brain2_checkout
    folder = File.join(@instances, "demo")
    oracle_demo(folder, brain2)

    assert_parity folder, brain2
  end

  SEEDS.each do |seed|
    test "answers the generated instance of seed #{seed} as Brain 2's MCP server did, but for the allowed differences" do
      brain2 = brain2_checkout
      folder = File.join(@instances, "seed-#{seed}")
      oracle "generate.py", "--seed", seed.to_s, "--events", EVENTS, "--out", folder, "--brain2", brain2, "--now", ORACLE_NOW

      assert_parity folder, brain2
    end
  end

  test "lists every allowed difference of the read tools under a tool that is served" do
    sections = allowed.keys

    assert_empty sections - BrainMcp::ReadTools.names, "a section names a tool BrainMcp::ReadTools serves"
    sections.each do |section|
      entry = YAML.load_file(ALLOWED).find { it["keys"] && it["keys"]["section"] == section }
      assert entry.values_at("brain2", "brain3", "reason").all?(&:present?), section
    end
  end

  private
    def oracle_demo(folder, brain2)
      script = "import sys; from pathlib import Path; sys.path.insert(0, sys.argv[1]); from brainlib import demo; demo.build(Path(sys.argv[2]))"
      _, err, status = Open3.capture3({ "BRAIN_NOW" => ORACLE_NOW }, "python3", "-I", "-B", "-c", script, brain2, folder, chdir: @instances)
      assert status.success?, "demo.build failed: #{err}"
    end

    def assert_parity(folder, brain2)
      expected = JSON.parse(oracle("mcp_outputs.py", folder, "--brain2", brain2, "--now", ORACLE_NOW))
      @differences = []

      travel_to Time.zone.parse(ORACLE_NOW) do
        Current.set(zone: ActiveSupport::TimeZone["America/Sao_Paulo"]) do
          import(folder)
          expected["calls"].each { |call| compare(call["name"], call["arguments"], call["output"]) }
        end
      end

      assert_empty @differences, "Brain differs from the oracle where no allowed difference says why:\n#{@differences.join("\n")}"
    end

    def compare(name, arguments, brain2)
      arguments = arguments.deep_stringify_keys
      brain3 = answer(name, arguments)

      if brain2.key?("error") || (brain2["result"].is_a?(Hash) && (brain2["result"].key?("erro") || brain2["result"].key?("ambiguo")))
        compare_refusal(name, arguments, brain2["result"] || { "erro" => brain2["error"] }, brain3)
      elsif name == "brain_search"
        compare_search(arguments, brain2["result"], brain3)
      elsif name == "brain_query"
        compare_query(arguments, brain2["result"], brain3)
      elsif name == "brain_read" && arguments["path"].start_with?("PLANNING/")
        assert_equal "not_found", brain3.dig("error", "code"), "the plan is no file in Brain (read-tools-read)"
      else
        compare_tree(name, "", brain2["result"], brain3)
      end
    end

    # The call as /mcp would make it, with a token that reads; a refusal in F-06's shape.
    def answer(name, arguments)
      BrainMcp::ReadTools.call(BrainMcp::Access.new(token: "", scopes: %w[ read ], presence: "agent"), BrainMcp::ReadTools.find(name), arguments).as_json
    rescue Brain::Error => error
      { "ok" => false, "error" => error.to_h.stringify_keys }
    end

    # Brain 2's `erro` and `ambiguo` dicts are F-06's `not_found` and `ambiguous` here (the checklist's reading); the words
    # are compared where Brain 2's are kept whole (a project that is not there). brain_query's refusals — a write, a
    # second statement, a pragma, an attach, a statement past the deadline — are `usage`, the command layer's word.
    def compare_refusal(name, arguments, brain2, brain3)
      code = brain2.key?("ambiguo") ? "ambiguous" : name == "brain_query" ? "usage" : "not_found"
      differ "#{name} #{arguments}: a refusal", code, brain3.dig("error", "code")
      differ "#{name} #{arguments}: the refusal's words", brain2["erro"], brain3.dig("error", "message") if name == "brain_project" && brain2["erro"]
    end

    # brain_query (P4-04a): the answers over Brain 2's index tables and Brain's views, walked together like any
    # other output. Two readings: Brain 2's aliases also folded each person's own name into the table, and Brain's
    # view holds only the other names — the own-name rows of Brain 2's answer go; and a person fiche's aliases are
    # compared in Brain's folded-form order, Brain 2's having been its Python set's iteration.
    def compare_query(arguments, brain2, brain3)
      if arguments["sql"].to_s.include?("FROM aliases")
        own = Person.pluck(:name).map { Folding.fold(it) }
        brain2 = Array(brain2).reject { own.include?(it["alias_fold"]) }
      elsif arguments.key?("person") && brain2.is_a?(Hash)
        brain2 = { **brain2, "aliases" => Array(brain2["aliases"]).sort }
        brain3 = { **brain3, "aliases" => Array(brain3["aliases"]).sort }
      end

      compare_tree("brain_query", "", brain2, brain3)
    end

    # The hits both indexes hold, as sets of kind and title (an artifact is named by its path there and its original's
    # code here), and a partial match's mark; the rank is each engine's (read-tools-search).
    def compare_search(arguments, brain2, brain3)
      # An artifact's entity row is named by its path there, so it is kept by its kind; the document rows (artefato-md,
      # raw, planejamento) are not records and are left out.
      theirs = brain2.select { it["kind"].in?(CORE_KINDS) && (it["kind"] == "artefato" || !it["id"].to_s.include?("/")) }.map { it.slice("kind", "title") }
      ours = brain3.is_a?(Hash) ? [] : brain3.map { it.slice("kind", "title") }
      differ "brain_search #{arguments}: the hits", theirs.sort_by(&:values), ours.sort_by(&:values)
      if theirs.any? && ours.any?
        differ "brain_search #{arguments}: partial", brain2.all? { it["match"] }, brain3.all? { it["match"] }
      end
      (brain3.is_a?(Array) ? brain3 : []).each { assert_equal %w[ date id kind path score title ], it.keys.sort, "Brain 2's hit keys" }
    end

    # Walks both outputs together: a hash by its keys (a key one side may leave out, `missing` or `extra`, is compared
    # when both answer it and skipped when one does not; a key Brain 3 adds for an absent text, which Brain 2 left out,
    # is fine when it is blank), a list in order, a leaf by its value unless it may differ, is an absent text, or is a
    # vault path Brain 3 names by the original's code.
    def compare_tree(section, path, brain2, brain3)
      missing, extra, values = allowed.fetch(section, [ [], [], [] ])

      if brain2.is_a?(Hash) && brain3.is_a?(Hash)
        keys = brain2.keys & brain3.keys
        differ "keys of #{section}#{path}", (keys + (brain2.keys - brain3.keys - missing)).sort,
          (keys + (brain3.keys - brain2.keys).reject { |key| extra.include?(key) || BLANKS.include?(brain3[key]) }).sort
        keys.each { |key| compare_tree(section, "#{path}/#{key}", brain2[key], brain3[key]) unless values.include?(key) }
      elsif brain2.is_a?(Array) && brain3.is_a?(Array)
        differ "#{section}#{path}: how many", brain2.size, brain3.size
        brain2.zip(brain3).each_with_index { |(a, b), index| compare_tree(section, "#{path}[#{index}]", a, b) }
      elsif BLANKS.include?(brain2) && BLANKS.include?(brain3)
        true
      elsif brain2.is_a?(String) && brain2.start_with?("PROCESSED/", "RAW/") && original_code(brain2) == brain3
        true
      elsif brain2.is_a?(String) && brain3.is_a?(String) && brain2.start_with?("plan-") && brain3.start_with?("plan-")
        true # a plan change is plan-<seq> there and plan-<id> here (timeline-plan-id)
      elsif brain2.is_a?(String) && brain3.is_a?(String) && path.end_with?("/note") && python_str(brain2) == brain3
        true # a history value: Brain 2 printed it as str() did, Brain renders it its own way (read-tools-project)
      else
        differ "#{section}#{path}", brain2, brain3
      end
    end

    # The original an imported Brain 2 path names: a RAW path through its capture, a PROCESSED one through the artifact
    # written from it (its Brain 2 id rides in the event's envelope).
    def original_code(path)
      if (event = Event.find_by(action: "original_captured", source: path))
        event.eventable.code
      elsif (artifact = Event.where(action: "v2_artifact_added").find_by("json_extract(particulars, '$.v2.id') = ?", path)&.eventable)
        artifact.original.code
      end
    end

    def differ(what, brain2, brain3)
      @differences << "#{what}: Brain 2 #{brain2.inspect}, Brain #{brain3.inspect}" unless brain2 == brain3
      brain2 == brain3
    end

    # Each read tool's `missing`, `extra` and `values`, from every allowed difference of that section.
    def allowed
      @allowed ||= YAML.load_file(ALLOWED).filter_map { it["keys"] }
        .select { it["section"].in?(BrainMcp::ReadTools.names) }
        .group_by { it["section"] }
        .transform_values { |entries| [ entries.flat_map { it.fetch("missing", []) }, entries.flat_map { it.fetch("extra", []) }, entries.flat_map { it.fetch("values", []) } ] }
    end
end

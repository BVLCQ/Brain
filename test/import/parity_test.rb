require "test_helper"
require "json"
require_relative "import_test_helper"
require_relative "brain3_state"

# Import parity (P1-20, spec/09 §5): the pinned Brain 2 checkout builds its demo and the generated instances of seeds
# 1–10 (all 67 types, legacy codes, unicode, supersedes, merges, reopen cycles, suggested dues, lateral stages), dumps
# its folded state as the oracle's JSON (P0-03), and Brain imports the same folder. Every section, every record and
# every key must match, but for the differences test/import/allowed_differences.yml lists with their reasons: a key
# Brain 2 has and Brain does not is `missing`, one only Brain has is `extra`, for that section. Like the other oracle
# tests, it runs where the pinned checkout is (import.yml checks it out) and skips elsewhere, saying so.
class Brain2ParityTest < ActiveSupport::TestCase
  include ImportTestHelper

  ALLOWED = Rails.root.join("test/import/allowed_differences.yml")
  SEEDS = 1..10
  EVENTS = "110"

  # Each list section of the dump, and the key its records are matched by.
  LISTS = {
    "people" => "id", "tasks" => "id", "decisions" => "id", "wins" => "id", "proposals" => "id", "questions" => "id",
    "planning.goals" => "id", "planning.projects" => "id", "planning.projects.deliverables" => "id", "portfolio.areas" => "id",
    "portfolio.processes" => "id", "portfolio.opportunities" => "id", "artifacts" => "raw", "doc_links" => %w[ target ref ]
  }.freeze

  test "imports Brain 2's demo with its state, but for the allowed differences" do
    brain2 = brain2_checkout
    folder = File.join(@instances, "demo")
    oracle_demo(folder, brain2)

    assert_parity folder, brain2
  end

  SEEDS.each do |seed|
    test "imports the generated instance of seed #{seed} with Brain 2's state, but for the allowed differences" do
      brain2 = brain2_checkout
      folder = File.join(@instances, "seed-#{seed}")
      oracle "generate.py", "--seed", seed.to_s, "--events", EVENTS, "--out", folder, "--brain2", brain2, "--now", ORACLE_NOW

      assert_parity folder, brain2
    end
  end

  test "lists every allowed difference of the parity sections under a section the dump has" do
    sections = allowed_keys.keys

    assert sections.all? { it.start_with?("state.") }, sections.inspect
    assert_empty sections.map { it.delete_prefix("state.") } - LISTS.keys - %w[ meta planning portfolio view_model ]
  end

  private
    def oracle_demo(folder, brain2)
      script = "import sys; from pathlib import Path; sys.path.insert(0, sys.argv[1]); from brainlib import demo; demo.build(Path(sys.argv[2]))"
      _, err, status = Open3.capture3({ "BRAIN_NOW" => ORACLE_NOW }, "python3", "-I", "-B", "-c", script, brain2, folder, chdir: @instances)
      assert status.success?, "demo.build failed: #{err}"
    end

    def assert_parity(folder, brain2)
      expected = JSON.parse(oracle("dump_state.py", folder, "--brain2", brain2, "--now", ORACLE_NOW))

      @differences = []
      travel_to Time.zone.parse(ORACLE_NOW) do
        Current.set(zone: ActiveSupport::TimeZone["America/Sao_Paulo"]) do
          import(folder)
          compare "", expected, Brain3State.new.to_h
        end
      end

      assert_empty @differences, "Brain differs from the oracle where no allowed difference says why:\n#{@differences.join("\n")}"
    end

    def differ(what, brain2, brain3)
      @differences << "#{what}: Brain 2 #{brain2.inspect}, Brain #{brain3.inspect}" unless brain2 == brain3
      brain2 == brain3
    end

    # Walks both dumps section by section: a hash by its keys, a list section by its records' key.
    def compare(section, brain2, brain3)
      missing, extra = allowed_keys.fetch("state.#{section}".delete_suffix("."), [ [], [] ])

      if brain2.is_a?(Hash) && (section.empty? || nested?(section, brain2))
        keys = brain2.keys - missing
        differ "keys of #{section.presence || "the dump"}", keys.sort, (brain3.keys - extra).sort
        keys.each { compare([ section.presence, it ].compact.join("."), brain2[it], brain3[it]) }
      elsif LISTS.key?(section)
        compare_records(section, brain2, brain3, missing, extra)
      else
        differ section, brain2, brain3
      end
    end

    def nested?(section, value)
      %w[ planning portfolio meta view_model ].include?(section) && value.is_a?(Hash)
    end

    def compare_records(section, brain2, brain3, missing, extra)
      key = LISTS.fetch(section)
      expected, actual = [ brain2, brain3 ].map { |records| records.index_by { it.values_at(*Array(key)) } }
      differ "records of #{section}", expected.keys.sort_by(&:to_s), actual.keys.sort_by(&:to_s)

      expected.each do |id, record|
        next unless (mine = actual[id])

        differ "keys of #{section} #{id.join(" ")}", (record.keys - missing).sort, (mine.keys - extra).sort
        (record.keys - missing).each do |field|
          if field == "deliverables" && section == "planning.projects"
            compare_records("planning.projects.deliverables", record[field], mine[field], *allowed_keys.fetch("state.planning.projects.deliverables", [ [], [] ]))
          else
            differ "#{section} #{id.join(" ")} #{field}", record[field], mine[field]
          end
        end
      end
    end

    # The `missing` and `extra` keys of each parity section, from every allowed difference that names one.
    def allowed_keys
      @allowed_keys ||= YAML.load_file(ALLOWED).filter_map { it["keys"] }.select { it["section"].start_with?("state.") }
        .group_by { it["section"] }.transform_values { |entries| [ entries.flat_map { it.fetch("missing", []) }, entries.flat_map { it.fetch("extra", []) } ] }
    end
end

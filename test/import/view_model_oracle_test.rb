require "test_helper"
require "json"
require "open3"

# View-model parity with the oracle on the same keys (P1-18): the view model Brain 2 builds for a generated instance,
# as test/import/oracle/dump_state.py dumps it, has the keys Brain 3's queries answer with, but for the differences
# test/import/allowed_differences.yml lists, each with a reason. Comparing the values is P1-20's, once the importer
# can load the same instance.
class ViewModelOracleTest < ActiveSupport::TestCase
  include TaskTestHelper

  ORACLE_DIR = Rails.root.join("test/import/oracle")
  ALLOWED = Rails.root.join("test/import/allowed_differences.yml")
  ENTRY_KEYS = %w[ id query brain2 brain3 reason ]

  test "gives every allowed difference its query, what each Brain does and the reason" do
    entries = YAML.load_file(ALLOWED)

    assert_equal entries.size, entries.map { it["id"] }.uniq.size, "ids are unique"
    entries.each do |entry|
      assert_equal ENTRY_KEYS, entry.keys - %w[ keys ], entry["id"]
      assert entry.values_at(*ENTRY_KEYS).all?(&:present?), entry["id"]
      assert_empty entry.fetch("keys", {}).keys - %w[ section missing extra values ], entry["id"]
    end
  end

  test "answers with Brain 2's view-model keys" do
    brain2_dir = ENV["BRAIN2_DIR"] || File.expand_path("~/Github/oss/brain2")
    skip "Brain 2 checkout not present in this environment (verified in import.yml CI)" unless File.file?(File.join(brain2_dir, "brainlib/core.py"))
    head, = Open3.capture2("git", "-C", brain2_dir, "rev-parse", "HEAD")
    skip "Brain 2 checkout is not at the pinned commit (import.yml checks out the pin)" unless head.strip == ORACLE_DIR.join("BRAIN2_COMMIT").read.strip

    sections(dump(brain2_dir).fetch("view_model")).each do |section, (brain2_keys, brain3_keys)|
      missing, extra = allowed_keys(section)

      assert_equal (brain2_keys.map(&:to_s) - missing).sort, (brain3_keys.map(&:to_s) - extra).sort, section
    end
  end

  private
    def dump(brain2_dir)
      Dir.mktmpdir("brain2-view-model-") do |dir|
        oracle "generate.py", "--seed", "1", "--events", "110", "--out", dir, "--brain2", brain2_dir
        JSON.parse(oracle("dump_state.py", dir, "--brain2", brain2_dir))
      end
    end

    def oracle(script, *args)
      out, err, status = Open3.capture3("python3", "-I", "-B", ORACLE_DIR.join(script).to_s, *args)
      assert status.success?, "#{script} failed: #{err}"
      out
    end

    # Each section of Brain 2's view model beside the query that answers it in Brain 3.
    def sections(view_model)
      projects = view_model.fetch("projects")
      project = Project::Page.new("PROJ-91")

      {
        "counts" => [ view_model["counts"].keys, Cockpit.new.numbers.keys ],
        "agenda" => [ keys_of(view_model["agenda"]), Cockpit::AgendaItem.members ],
        "wins" => [ view_model["wins"].keys, Win::Weeks.new.to_h.keys ],
        "wins.weeks" => [ keys_of(view_model["wins"]["weeks"]), Win::Weeks::Week.members ],
        "timeline" => [ view_model["timeline"].keys, Timeline.new.to_h.keys ],
        "timeline.past" => [ keys_of(view_model["timeline"]["past"]), Timeline::Past.members ],
        "timeline.future" => [ keys_of(view_model["timeline"]["future"]), Timeline::Future.members ],
        "decisions" => [ keys_of(view_model["decisions"]), Decision::Log::Row.members ],
        "people" => [ keys_of(view_model["people"]), People::Row.members ],
        "goals" => [ keys_of(view_model["goals"]), Goal::Page.new("GOAL-91").to_h.keys ],
        "projects" => [ keys_of(projects), project.to_h.keys ],
        "projects.actions" => [ keys_of(projects.map { it["actions"] }), project.actions.keys ],
        "projects.deliverables" => [ keys_of(projects.flat_map { it["deliverables"] }), PlanningTree::DeliverableNode.members ],
        "projects.people" => [ keys_of(projects.flat_map { it["people"] }), Project::Page::Member.members ],
        "projects.timeline" => [ keys_of(projects.flat_map { it["timeline"] }), Project::Page::Entry.members ],
        "portfolio" => [ view_model["portfolio"].keys, Opportunities::Portfolio.new.to_h.keys ]
      }
    end

    def keys_of(rows)
      assert rows.any?, "the oracle's instance has rows to compare"
      rows.flat_map(&:keys).uniq
    end

    def allowed_keys(section)
      entries = YAML.load_file(ALLOWED).filter_map { it["keys"] }.select { it["section"] == section }
      [ entries.flat_map { it.fetch("missing", []) }, entries.flat_map { it.fetch("extra", []) } ]
    end
end

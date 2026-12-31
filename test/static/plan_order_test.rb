require "test_helper"

# The plan's tasks must not hide an ordering cycle, and the phase number is the order of execution (N-13): a task
# depends only on tasks of its own phase or of an earlier one, and inside its phase only on lower-numbered tasks. A
# task's "Done when" may only require what its dependencies (directly or transitively) build.
class PlanOrderTest < ActiveSupport::TestCase
  PHASES_DIR = Rails.root.join("docs/plan/phases")
  # A task's id, its part's letter included (`P4-11b`, `P4-08d`).
  TASK_ID = /P\d+-\d+[a-z]?/
  # The Core door runner is built in P6-01a (docs/spec/06-doors.md; phase-6-doors.md).
  DOOR_RUNNER_TASK = "P6-01a"
  # The agent and service extension points, where an extension's door gets its declared tools.
  AGENT_POINTS_TASK = "P4-12"
  DOOR_RUN = /\bdoors?\s+runs?\b/i
  DEFERRED = /\b(later extension|after 3\.0|not in 3\.0|outside 3\.0)\b/i

  def setup
    @tasks = {}
    PHASES_DIR.glob("phase-*.md").each do |path|
      text = path.read
      text.each_line do |line|
        cells = line.split(/(?<!\\)\|/).map(&:strip)
        next unless cells[1]&.match?(/\A#{TASK_ID}\z/o) && cells.size >= 7

        @tasks[cells[1]] = { done_when: cells[4], depends: parse_depends(cells[6]) }
      end
      text.scan(/^### (#{TASK_ID})[^\n]*\n(.*?)(?=^### |\z)/mo).each do |id, body|
        @tasks[id] = { done_when: body[/\*\*Done when:\*\*([^\n]*)/, 1].to_s, depends: parse_depends(body[/\*\*Depends on:\*\*([^\n]*)/, 1].to_s) }
      end
    end
  end

  test "parses the plan's task tables and sections" do
    assert_includes @tasks.keys, DOOR_RUNNER_TASK
    assert_includes @tasks.keys, AGENT_POINTS_TASK
    assert_includes @tasks.keys, "P1-01"
  end

  test "the Depends graph has no cycle" do
    state = {}
    visit = lambda do |id, path|
      return if state[id] == :done
      flunk "dependency cycle: #{(path + [ id ]).join(' → ')}" if state[id] == :visiting

      state[id] = :visiting
      @tasks.fetch(id, { depends: [] })[:depends].each { |dep| visit.call(dep, path + [ id ]) }
      state[id] = :done
    end
    @tasks.each_key { |id| visit.call(id, []) }
    assert_equal @tasks.keys.sort, state.keys.select { |id| @tasks.key?(id) }.sort
  end

  test "every dependency is a task of the plan" do
    @tasks.each do |id, task|
      task[:depends].each { |dep| assert @tasks.key?(dep), "#{id} depends on #{dep}, which is not a task of the plan" }
    end
  end

  # The report of Phase 3 counts every command of the phase, so no part of a split task is left out of what it waits for.
  test "the parity report waits for every task of its phase before it" do
    before = @tasks.keys.select { |id| id.match?(/\AP3-\d+[a-z]?\z/) && id[/-(\d+)/, 1].to_i < 16 }

    assert_includes before, "P3-12b"
    assert_empty before - @tasks.fetch("P3-16")[:depends]
  end

  test "phase numbers are the order of execution" do
    @tasks.each do |id, task|
      phase, number, part = position(id)
      task[:depends].each do |dep|
        dep_phase, dep_number, dep_part = position(dep)
        assert dep_phase < phase || (dep_phase == phase && (dep_number < number || (dep_number == number && (part.empty? || dep_part < part)))),
          "#{id} depends on #{dep}, which comes after it in the plan"
      end
    end
  end

  test "the phase files defer nothing" do
    PHASES_DIR.glob("phase-*.md").each do |path|
      assert_no_match DEFERRED, path.read, "#{path.basename} defers work; Brain 3 ships complete (N-13)"
    end
  end

  test "only tasks after the Core door runner require a door run in their Done when" do
    door_runs = @tasks.select { |_, task| task[:done_when].match?(DOOR_RUN) }
    assert_includes door_runs.keys, DOOR_RUNNER_TASK

    door_runs.each do |id, _|
      assert id == DOOR_RUNNER_TASK || ancestors(id).include?(DOOR_RUNNER_TASK),
        "#{id}'s Done when requires a door run, but the door runner (#{DOOR_RUNNER_TASK}) is not among its dependencies"
    end
  end

  test "the declared-tools door run is checked where the door runner is built" do
    assert_match(/runs with only its declared tools/, @tasks.fetch(DOOR_RUNNER_TASK)[:done_when])
    assert_match(/declared tools/, @tasks.fetch(AGENT_POINTS_TASK)[:done_when])
  end

  private

  # The phase, the task's number and the part's letter ("" before "a" before "b"), so a part depends on the one
  # before it inside its own number. A task with no letter may also wait for a part cut out of it (P8-12 for P8-12a).
  def position(id)
    phase, number = id.delete_prefix("P").split("-")
    [ phase.to_i, number.to_i, number.sub(/\A\d+/, "") ]
  end

  def parse_depends(cell)
    ids = cell.scan(TASK_ID)
    cell.scan(/(P(\d+)-(\d+))\s*…\s*P\2-(\d+)/).each do |_, phase, from, to|
      (from.to_i..to.to_i).each { |n| ids << format("P%s-%02d", phase, n) }
    end
    ids.uniq
  end

  def ancestors(id, seen = Set.new)
    @tasks.fetch(id, { depends: [] })[:depends].each do |dep|
      next if seen.include?(dep)

      seen << dep
      ancestors(dep, seen)
    end
    seen
  end
end

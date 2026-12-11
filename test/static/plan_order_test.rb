require "test_helper"

# The plan's task tables must not hide an ordering cycle: a task's "Done when" may only require what its
# dependencies (directly or transitively) build.
class PlanOrderTest < ActiveSupport::TestCase
  PHASES_DIR = Rails.root.join("docs/plan/phases")
  TASK_ID = /P\d+-\d+/
  # The Core door runner is built in P6-01 (docs/spec/06-doors.md; phase-6-doors.md).
  DOOR_RUNNER_TASK = "P6-01"
  DOOR_RUN = /\bdoors?\s+runs?\b/i

  def setup
    @tasks = {}
    PHASES_DIR.glob("phase-*.md").each do |path|
      path.read.each_line do |line|
        cells = line.split(/(?<!\\)\|/).map(&:strip)
        next unless cells[1]&.match?(/\A#{TASK_ID}\z/o) && cells.size >= 7

        @tasks[cells[1]] = { done_when: cells[4], depends: parse_depends(cells[6]) }
      end
    end
  end

  test "parses the plan's task tables" do
    assert_includes @tasks.keys, DOOR_RUNNER_TASK
    assert_includes @tasks.keys, "P11-11"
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
    assert_match(/declared tools/, @tasks.fetch("P11-11")[:done_when])
  end

  private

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

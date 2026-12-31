# How long Brain takes to start, each program in a process of its own: the app until it answers, and the `brain` command, which an
# agent starts for each call. What they read of the database at the start is what would grow.
require "open3"

program = ->(*command, **options) { Process.spawn(ENV.to_h.merge("RAILS_LOG_LEVEL" => "fatal"), RbConfig.ruby, *command, chdir: Rails.root.to_s, out: File::NULL, err: File::NULL, **options) }
spent = -> { Process.times.then { it.cutime + it.cstime } }
take = ->(name, runs:, &act) {
  all = Array.new(runs) do
    cpu, wall = spent.call, Process.clock_gettime(Process::CLOCK_MONOTONIC)
    act.call
    { queries: 0, rows: 0, objects: 0, cpu: ((spent.call - cpu) * 1000).round(1), wall: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - wall) * 1000).round(1) }
  end
  READINGS.taken[name] = all.min_by { it[:cpu] }.merge(wall: all.map { it[:wall] }.min)
  warn "#{name}: #{READINGS.taken[name]}"
}

take.("bin/brain, its help", runs: 5) { Process.wait(program.("bin/brain", "--help")) }
take.("the app loaded (rails runner)", runs: 3) { Process.wait(program.("bin/rails", "runner", "nil")) }
take.("the app loaded and its tables read", runs: 3) { Process.wait(program.("bin/rails", "runner", "Shell.new(path: '/')")) }

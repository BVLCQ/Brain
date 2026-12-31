# The volume a measurement runs on, in the data folder `run` made for it and in no other.
folder = Pathname(ENV.fetch("BRAIN_DATA_DIR"))
abort "#{folder} is not a benchmark's" unless folder.join("brain-scale-benchmark").file? && Task.none?

started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
Event.suppressing_turbo_broadcasts do
  DemoContent.create
  DemoContent::Scale.new(ARGV.fetch(0)).create
end
puts format("%s in %.0f s", DemoContent.counts.select { |_, count| count.positive? }.map { |table, count| "#{table} #{count}" }.join(", "),
  Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)

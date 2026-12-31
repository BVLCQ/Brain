# Measures one part of Brain (`pages`, `agents`, `writes`, `background`, `start`) in the data folder `run` copied for it.
require_relative "readings"

part, into = ARGV
abort "not a benchmark's data folder" unless Pathname(ENV.fetch("BRAIN_DATA_DIR")).join("brain-scale-benchmark").file?

# Nothing it measures leaves this process: what would look for a server on this computer finds none.
[ TCPSocket, UNIXSocket, Socket ].each do |kind|
  kind.singleton_class.prepend(Module.new { %i[ open new tcp unix ].each { |name| define_method(name) { |*, **| raise Errno::ECONNREFUSED } } })
end

READINGS = Readings.new
Readings.install

# The one with the most of `count`, for a record page with a long history.
def longest(model) = model.find(Event.where(eventable_type: model.name).group(:eventable_id).order(Arel.sql("COUNT(*) DESC")).limit(1).pick(:eventable_id))

def loads = File.executable?("/usr/sbin/sysctl") ? `/usr/sbin/sysctl -n vm.loadavg`.split[1].to_f : File.read("/proc/loadavg").split.first.to_f

before = loads
require_relative part
File.write(into, JSON.pretty_generate(counts: DemoContent.counts.select { |_, count| count.positive? }, load: [ before, loads ], readings: READINGS.taken))

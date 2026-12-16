# Início's render time and query count on this checkout's database (testing.md §7, P2-15). Not part of the suite: run it
# on the demo, then on the scale fixture, and compare with the targets in docs/reports/phase-2.md.
#
#   bin/rails demo:reset && bin/rails runner test/performance/home_benchmark.rb
#   bin/rails "demo:scale[1000]" && bin/rails runner test/performance/home_benchmark.rb
#
# It signs the demo owner in through /dev/session, warms Início up, then times RUNS requests in this process, one at a
# time, with the log at warn: the time the app takes to answer, without a browser or a network.
RUNS = Integer(ENV.fetch("RUNS", 30))
WARMUP = Integer(ENV.fetch("WARMUP", 5))
# Another page to time the same way (`PAGE=/tarefas`): the shell every page shares costs the same on each.
PAGE = ENV.fetch("PAGE", "/")

Rails.logger.level = :warn
volume = format("%d tasks, %d goals, %d originals, %d decisions, %d wins", Task.count, Goal.count, Original.count, Decision.count, Win.count)
ActiveRecord::Base.logger = nil

session = ActionDispatch::Integration::Session.new(Rails.application)
session.host! "127.0.0.1"
session.get "/dev/session"
abort "could not sign the demo owner in: #{session.response.status}" unless session.response.redirect?

WARMUP.times { session.get PAGE }

queries = 0
counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) }
times = Array.new(RUNS) do
  queries = 0
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { session.get PAGE }
  abort "#{PAGE} answered #{session.response.status}" unless session.response.successful?
  (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000
end.sort

percentile = ->(p) { times[((times.size - 1) * p).round] }
puts "#{PAGE} on #{volume} (#{Rails.env}, #{RUNS} runs)"
puts format("  median %.1f ms · p95 %.1f ms · max %.1f ms · %d queries · %d KB",
  percentile.(0.5), percentile.(0.95), times.last, queries, session.response.body.bytesize / 1024)

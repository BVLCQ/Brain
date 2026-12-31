# What an act costs, read where the machine's load does not reach: the queries it sends (cached ones apart), the rows SQLite
# steps over in scans and the steps of its programs, the objects Ruby makes and the processor time of the thread. The wall time
# is the best of the runs, for scale only.
class Readings
  RUNS = Integer(ENV.fetch("RUNS", 5))

  # Adds each statement's own counters to the reading under way.
  module Counted
    COUNTERS = { rows: :fullscan_steps, steps: :vm_steps }.freeze

    private
      def perform_query(raw_connection, sql, binds, type_casted_binds, prepare:, **)
        before = Readings.current&.fetch(:steps, 0)
        super.tap do
          Readings.count_statement(@statements[sql]) if prepare
          Readings.current[:sql].then { it[sql] = [ it[sql].first + 1, it[sql].last + Readings.current[:steps] - before ] } if ENV["SQL"] && before
        end
      end
  end

  # One that is not kept is read as it is closed.
  module Closed
    def close
      Readings.count_statement(self) unless closed?
      super
    end
  end

  class << self
    attr_accessor :current

    def count_statement(statement)
      before = statement.instance_variable_get(:@read_before) || {}
      now = Counted::COUNTERS.transform_values { statement.stat(it) }
      statement.instance_variable_set(:@read_before, now)
      now.each { |name, value| current[name] += value - before.fetch(name, 0) } if current
    end

    def install
      ActiveRecord::ConnectionAdapters::SQLite3Adapter.prepend(Counted)
      SQLite3::Statement.prepend(Closed)
      ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        next if current.nil? || payload[:name].in?(%w[ SCHEMA TRANSACTION ])

        payload[:cached] ? current[:cached] += 1 : current[:queries] += 1
      end
    end
  end

  attr_reader :taken

  def initialize
    @taken = {}
  end

  # The block is what is measured; it may answer the bytes it made. `before` runs ahead of each run and is not counted.
  def take(name, runs: RUNS, warmup: 2, before: nil)
    return if ENV["MATCH"] && !name.match?(ENV["MATCH"])

    warmup.times { yield before&.call }
    all = Array.new(runs) do
      given = before&.call
      read { yield given }
    end
    best = all.min_by { it[:cpu] }
    @taken[name] = best.except(:sql).merge(wall: all.map { it[:wall] }.min)
    warn format("%-60s %5d q %8d rows %8d objects %8.1f cpu %8.1f ms", name, *@taken[name].values_at(:queries, :rows, :objects, :cpu, :wall))
    best[:sql].sort_by { |_, (count, steps)| -[ count * 500, steps ].max }.first(ENV["SQL"].to_i)
      .each { |sql, (count, steps)| warn "      #{count}× #{steps} steps: #{sql.squish.truncate(300)}" }
  rescue StandardError => error
    warn "#{name}: #{error.class}: #{error.message.truncate(300)}", error.backtrace.first(3)
    @taken.delete(name)
  end

  private
    def read
      GC.start
      Readings.current = Hash.new(0).merge(sql: Hash.new([ 0, 0 ]))
      objects, cpu, wall = GC.stat(:total_allocated_objects), clock(Process::CLOCK_THREAD_CPUTIME_ID), clock(Process::CLOCK_MONOTONIC)
      size = yield
      reading = { cpu: (clock(Process::CLOCK_THREAD_CPUTIME_ID) - cpu).round(1), wall: (clock(Process::CLOCK_MONOTONIC) - wall).round(1),
        objects: GC.stat(:total_allocated_objects) - objects }
      reading.merge(queries: 0, cached: 0, rows: 0, steps: 0).merge(Readings.current).merge(size.is_a?(Integer) ? { kb: size / 1024 } : {})
    ensure
      Readings.current = nil
    end

    def clock(which) = Process.clock_gettime(which, :float_millisecond)
end

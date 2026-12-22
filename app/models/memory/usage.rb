# One row of Brain's own usage record (P5-09b, spec/05 §7): the tokens of a call Brain made itself to the
# decider, or the tokens of a day of the memory server's calls, folded in by Memory::UsageFold. The cost meter
# reads this table before it asks the server for anything. Rows are written only here, by the domain methods
# below and by the fold — bookkeeping of calls, like the egress register's rows, never a fact with an event.
#
# A row records what happened and the price it was computed at, so "custo não estimado" stays honest: a row
# whose price snapshot is nil has no price, and is never read as free.
class Memory::Usage < ApplicationRecord
  SOURCES = %w[ decider server ].freeze
  KINDS = %w[ llm embedding rerank decision decider ].freeze
  RECORDED = %w[ tokens calls ].freeze

  validates :day, :model, presence: true
  validates :source, inclusion: { in: SOURCES }
  validates :kind, inclusion: { in: KINDS }
  validates :recorded, inclusion: { in: RECORDED }
  validates :calls, numericality: { only_integer: true, greater_than: 0 }
  validates :input_tokens, :output_tokens, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :price_input, :price_output, :price_request, numericality: { greater_than_or_equal_to: 0, allow_nil: true }

  class << self
    # One row per call Brain made to the decider (P5-09b): the tokens the wire gave, priced by the snapshot
    # taken with the call. A verdict without both sides — the systemone shape is not pinned yet, or the wire
    # counted nothing readable — records a call only, and the meter keeps its line "custo não estimado"
    # unless the slot runs on this machine.
    def record_decider_call(verdict, price:, at: Current.time)
      record_decider model: verdict.model, price:, at:, input_tokens: verdict.input_tokens, output_tokens: verdict.output_tokens
    end

    # A call that left the machine and came back without a verdict: it may have spent tokens that cannot be
    # read, so it is recorded as a call only — never dropped, never guessed at.
    def record_decider_failure(model:, price:, at: Current.time)
      record_decider model:, price:, at:, input_tokens: nil, output_tokens: nil
    end

    # The fold's day (Memory::UsageFold): one row per kind of call, operation and model, priced by the snapshot
    # the fold read. A day already folded is left exactly as it was, so re-running a day changes nothing; the
    # unique partial index keeps two folds writing the same day from doubling it.
    def record_server_day(day, lines, at: Current.time)
      transaction do
        lines.each do |line|
          key = fold_key(day, line)
          next if exists?(fold_key: key)

          create! day:, source: "server", kind: line.kind, operation: line.operation, model: line.model,
            calls: line.requests, input_tokens: line.input_tokens, output_tokens: line.output_tokens,
            recorded: line.recorded, fold_key: key, **price_snapshot(line.price)
        rescue ActiveRecord::RecordNotUnique
          nil # another fold wrote the same leaf first: its row stands, nothing doubles
        end
      end
    end

    # The month's lines for the meter (P5-09b), each with the price snapshot it was recorded at: one line per
    # kind of call, operation, model and snapshot, so the same leaf at two snapshots reads as two lines, each
    # priced at its own.
    def monthly_lines(period)
      where(day: period.begin.to_date..(period.end.to_date - 1.day)).order(:id).map(&:to_line)
        .group_by(&:key).values.map { it.reduce(:merge) }
    end

    # The newest day the fold wrote — the meter asks the server for the days after it — and the oldest it
    # holds, where its reading reaches back to.
    def newest_server_day
      where(source: "server").maximum(:day)
    end

    def oldest_server_day
      where(source: "server").minimum(:day)
    end

    private
      # One row of Brain's own record of a call to the decider (P5-09b), with the price snapshot taken with it.
      # "tokens" is recorded only when the verdict vouched for both sides: a verdict without them — the
      # systemone shape is not pinned yet, or the wire counted nothing readable — records a call only, and the
      # meter keeps its line "custo não estimado" unless the slot runs on this machine.
      def record_decider(model:, price:, at:, input_tokens:, output_tokens:)
        create! day: at.to_date, source: "decider", kind: "decider", operation: "same_task", model:,
          calls: 1, input_tokens: input_tokens.to_i, output_tokens: output_tokens.to_i,
          recorded: input_tokens && output_tokens ? "tokens" : "calls", **price_snapshot(price)
      end

      # The leaf key of a day's fold. JSON keeps it one key whatever a model or an operation names itself,
      # and keeps the fold of a day with no operation apart from any named one.
      def fold_key(day, line)
        JSON.generate([ day.to_s, line.kind, line.operation, line.model ])
      end

      # The price as the row keeps it: all nil when no price is known — never a zero, which would read as free.
      def price_snapshot(price)
        return { price_input: nil, price_output: nil, price_request: nil, price_source: nil, price_measured_on: nil } if price.nil?

        { price_input: price.input, price_output: price.output, price_request: price.request,
          price_source: price.source, price_measured_on: price.measured_on }
      end
  end

  # The row as the contract's Usage, the meter's line: what it counted and the price snapshot it was priced at.
  def to_line
    Brain::Extensions::MemoryProvider::Usage.new(kind:, operation:, model:, requests: calls,
      input_tokens:, output_tokens:, price: snapshot_price, recorded:)
  end

  # The row's price as the contract's Price, or nil when none was recorded — a nil price is not a local one.
  def snapshot_price
    return if price_source.blank? && price_input.nil? && price_output.nil? && price_request.nil?

    Brain::Extensions::MemoryProvider::Price.new(input: price_input, output: price_output, request: price_request,
      source: price_source, measured_on: price_measured_on)
  end
end

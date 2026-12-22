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
end

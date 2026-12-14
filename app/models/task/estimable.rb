# Effort, in minutes read from a duration (90m, 2h, 1h30, 1d), and priority.
module Task::Estimable
  extend ActiveSupport::Concern

  PRIORITIES = %w[ alta normal baixa ].freeze

  included do
    validates :priority, inclusion: { in: PRIORITIES }
    validates :effort_minutes, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  end
end

# A source on Fontes (G-03): only listed sources are ever read. A windowed source looks back `<n>` hours, days or
# weeks, at most 14 days; documents and repositories are read on change instead (spec/07 §7).
class Source < ApplicationRecord
  # Each kind is registered by an extension (N-02); until the extension core lands (P1-05), they are listed here.
  KINDS = %w[ gmail gcal slack jira drive drive-doc github granola ].freeze
  READ_ON_CHANGE = %w[ drive-doc github ].freeze

  WINDOW = /\A(?<count>[1-9][0-9]*)(?<unit>[hdw])\z/
  WINDOW_UNITS = { "h" => 1.hour, "d" => 1.day, "w" => 1.week }.freeze
  LONGEST_WINDOW = 14.days

  validates :kind, inclusion: { in: KINDS }
  validates :key, presence: true, uniqueness: { scope: :kind }
  validates :consecutive_failures, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :window_within_reach, unless: :read_on_change?
  validate :read_tools_are_a_list

  def read_on_change?
    kind.in?(READ_ON_CHANGE)
  end

  private
    def window_within_reach
      if (match = WINDOW.match(window.to_s))
        errors.add(:window, :too_long) if match[:count].to_i * WINDOW_UNITS[match[:unit]] > LONGEST_WINDOW
      else
        errors.add(:window, :invalid)
      end
    end

    def read_tools_are_a_list
      errors.add(:read_tools, :invalid) unless read_tools.is_a?(Array) && read_tools.all?(String)
    end
end

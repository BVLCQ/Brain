# The owner's preferences: the theme, export defaults and similar.
class Preference < ApplicationRecord
  # `auto` follows the operating system until the owner picks one of the two daisyUI themes.
  THEMES = %w[ auto brain brain-dark ].freeze

  validates :theme, inclusion: { in: THEMES }
  validate :export_defaults_are_a_hash

  private
    def export_defaults_are_a_hash
      errors.add(:export_defaults, :invalid) unless export_defaults.is_a?(Hash)
    end
end

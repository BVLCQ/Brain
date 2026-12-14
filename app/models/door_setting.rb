# A door's switch and its destinations on Configurações › Portas (spec/06 §2). Every door is off until the owner
# turns it on.
class DoorSetting < ApplicationRecord
  # The doors of spec/06. Extensions will declare theirs (N-07); until the extension core lands, they are listed here.
  DOORS = %w[ focus exports backup opportunity_drive feedback ].freeze

  validates :door, inclusion: { in: DOORS }, uniqueness: true
  validate :destinations_are_a_list

  private
    def destinations_are_a_list
      errors.add(:destinations, :invalid) unless destinations.is_a?(Array) && destinations.all? { it.is_a?(String) && it.present? }
    end
end

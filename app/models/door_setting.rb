# A door's switch and its destinations on Configurações › Portas (spec/06 §2). Every door is off until the owner
# turns it on.
class DoorSetting < ApplicationRecord
  # The doors of spec/06. Extensions will declare theirs (N-07); until the extension core lands, they are listed here.
  DOORS = %w[ focus exports backup opportunity_drive feedback ].freeze

  # The doors Configurações › Portas lists, in spec/06's order. P-07 dropped the feedback door; its setting stays valid
  # until the door's code goes, but no screen offers it.
  LISTED = (DOORS - %w[ feedback ]).freeze

  validates :door, inclusion: { in: DOORS }, uniqueness: true
  validate :destinations_are_a_list

  # Each listed door's setting, saved or the default one (off, no destinations).
  def self.listed
    saved = where(door: LISTED).index_by(&:door)
    LISTED.map { saved[it] || new(door: it) }
  end

  private
    def destinations_are_a_list
      errors.add(:destinations, :invalid) unless destinations.is_a?(Array) && destinations.all? { it.is_a?(String) && it.present? }
    end
end

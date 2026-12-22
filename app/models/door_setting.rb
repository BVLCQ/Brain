# A door's switch and its destinations on Configurações › Portas (spec/06 §2). Every door is off until the owner
# turns it on: turning it on is his consent, an owner act (ADR-0003), and each run through it is still approved on its
# exact payload. An extension declares its door in its manifest and the Core runs it (N-07); while the extension is
# off its door is closed and the consent stays, so turning the extension back on brings the door back (O-07).
class DoorSetting < ApplicationRecord
  include Eventable

  # The doors of spec/06. Extensions will declare theirs (N-07); until the extension core lands, they are listed here.
  DOORS = %w[ focus exports backup opportunity_drive feedback ].freeze

  # The doors Configurações › Portas lists, in spec/06's order. P-07 dropped the feedback door; its setting stays valid
  # until the door's code goes, but no screen offers it.
  LISTED = (DOORS - %w[ feedback ]).freeze

  acts :enabled, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { turn_off(prov:, source:) }
  acts :disabled, as: :fact, undo: ->(_event, prov: nil, source: nil, **) { turn_on(prov:, source:) }

  # A door is checked against the doors loaded now when its setting is first saved. A saved one stays valid when its
  # extension is no longer loaded, so turning it off, and undoing that, still work.
  validates :door, inclusion: { in: ->(_) { doors } }, on: :create
  validates :door, uniqueness: true
  validate :destinations_are_a_list

  class << self
    # The Core's doors and those the loaded extensions declare.
    def doors
      DOORS | declared.keys
    end

    # Each door a loaded extension declares, with the extension: `{ "batch_board" => "batches" }`.
    def declared
      Brain::Extensions.registry.manifests.flat_map { |manifest| manifest.doors.keys.map { [ it, manifest.name ] } }.to_h
    end

    # Each listed door's setting, saved or the default one (off, no destinations), then those of the doors the
    # extensions that are on declare.
    def listed
      of(LISTED | declared.select { |_door, extension| Brain::Extensions.on?(extension) }.keys)
    end

    # The settings of these doors, in their order, saved or the default one.
    def of(doors)
      saved = where(door: doors).index_by(&:door)
      doors.map { saved[it] || new(door: it) }
    end
  end

  # The extension that declares the door, or nil for one of the Core's.
  def extension
    self.class.declared[door]
  end

  # The tools the door's agent may use, as its declaration registered them (P4-12, spec/06 §2): nil for one of the
  # Core's — a door run of theirs hands the runner its own tools (P6-01) — and none for one that runs on this machine.
  def tools
    entry = Brain::Extensions.registry.entries(:door).find { it.key == door }
    entry&.attributes[:tools]
  end

  # The door's name: the Core's from Portas, an extension's from its own locale.
  def title
    if extension
      I18n.t("#{extension}.doors.#{door}.name", default: door)
    else
      I18n.t(door, scope: "configurations.doors.show.names")
    end
  end

  # What the door does, in one sentence, from the same place.
  def purpose
    if extension
      I18n.t("#{extension}.doors.#{door}.does", default: "")
    else
      I18n.t(door, scope: "configurations.doors.show.does")
    end
  end

  # Whether a run may pass: the owner's consent, and the door's extension on. A door neither the Core's nor a loaded
  # extension's is closed.
  def open?
    enabled && (extension ? Brain::Extensions.on?(extension) : DOORS.include?(door))
  end

  # A switch already where it is asked to be records nothing, as Preference#set_theme does.
  def turn_on(prov: nil, source: nil)
    transaction do
      unless enabled
        update!(enabled: true)
        track_event :enabled, prov:, source:, particulars: { door: }
      end
    end
  end

  def turn_off(prov: nil, source: nil)
    transaction do
      if enabled
        update!(enabled: false)
        track_event :disabled, prov:, source:, particulars: { door: }
      end
    end
  end

  private
    def destinations_are_a_list
      errors.add(:destinations, :invalid) unless destinations.is_a?(Array) && destinations.all? { it.is_a?(String) && it.present? }
    end
end

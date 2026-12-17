# The owner's preferences: the theme, export defaults and similar, and developer mode (N-06, spec/11 §8). One row.
class Preference < ApplicationRecord
  include Eventable

  # `auto` follows the operating system until the owner picks one of the two daisyUI themes.
  THEMES = %w[ auto brain brain-dark ].freeze

  # The word the owner types to turn developer mode on (N-06), as an approval's literal answer is typed (D-06).
  TYPED_CONSENT = "ok"

  # Turning developer mode on suspends the hard rules for native extensions, so it is the owner's alone, in person or
  # relayed with his typed "ok". Turning it off gives the guarantees back, and anyone present may; no undo turns it on
  # again for him, so that has no inverse (ADR-0003).
  acts :developer_mode_enabled, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { turn_off_developer_mode(prov:, source:) }
  acts :developer_mode_disabled, as: :fact, irreversible: "turning it on again takes the owner's typed ok"

  validates :theme, inclusion: { in: THEMES }
  validate :export_defaults_are_a_hash

  def self.current
    order(:id).first || new
  end

  # `typed` is what the owner typed in the gate's dialog, read as the gate reads it (Gate.typed_consent?: the ASCII spaces
  # at either end go, the case stays); an agent relaying him passes his words as the quote, in any case and spacing.
  # Anything but "ok" changes nothing.
  def turn_on_developer_mode(typed: nil, prov: nil, source: nil)
    unless Current.relaying? ? relayed_consent?(Current.quote) : Gate.typed_consent?(typed)
      raise Brain::Error::GateRequired, I18n.t("preferences.refusals.developer_mode_typed", action: "preference_developer_mode_enabled")
    end

    transaction do
      update!(developer_mode: true)
      track_event :developer_mode_enabled, prov:, source:
      Extension::Natives.developer_mode_on
    end
  end

  # Every native extension goes off with it, and nothing native loads at the next start (Extension::Natives).
  def turn_off_developer_mode(prov: nil, source: nil)
    transaction do
      update!(developer_mode: false)
      track_event :developer_mode_disabled, prov:, source:
      Extension::Natives.turn_off_all(prov:, source:)
    end
  end

  private
    def relayed_consent?(quote)
      quote.to_s.squish.downcase == TYPED_CONSENT
    end

    def export_defaults_are_a_hash
      errors.add(:export_defaults, :invalid) unless export_defaults.is_a?(Hash)
    end
end

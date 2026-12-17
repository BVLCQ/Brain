# The owner's preferences: the theme, export defaults and similar, developer mode (N-06, spec/11 §8) and the number
# keys he set on Atalhos (O-09). One row.
class Preference < ApplicationRecord
  include Eventable, Refusable

  # `auto` follows the operating system until the owner picks one of the two daisyUI themes.
  THEMES = %w[ auto brain brain-dark ].freeze

  # The word the owner types to turn developer mode on (N-06), as an approval's literal answer is typed (D-06).
  TYPED_CONSENT = "ok"

  # Turning developer mode on suspends the hard rules for native extensions, so it is the owner's alone, in person or
  # relayed with his typed "ok". Turning it off gives the guarantees back, and anyone present may; no undo turns it on
  # again for him, so that has no inverse (ADR-0003).
  acts :developer_mode_enabled, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { turn_off_developer_mode(prov:, source:) }
  acts :developer_mode_disabled, as: :fact, irreversible: "turning it on again takes the owner's typed ok"

  # Which page opens with which number is the owner's own arrangement (O-09): he changes it in person, or an agent
  # relays his words; its inverse puts the keys back as they were.
  acts :number_keys_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { arrange_number_keys(event.particulars["before"], prov:, source:) }

  # The theme is the owner's look of his own Brain: in person or relayed, and back to the one before on undo.
  acts :theme_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { set_theme(event.particulars["before"], prov:, source:) }

  validates :theme, inclusion: { in: THEMES }
  validate :export_defaults_are_a_hash
  validate :number_keys_are_pages_to_numbers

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

  # Aparência › Tema and the sidebar's switch: `auto` follows the system, `brain` and `brain-dark` stay. A theme that is
  # already the one records nothing.
  def set_theme(theme, prov: nil, source: nil)
    require_owner_gate(:theme_changed, :theme_owner_only)
    theme = theme.to_s
    refuse_to(:theme_changed, :theme_invalid, field: :theme, value: theme.first(40), themes: THEMES.join(", ")) unless THEMES.include?(theme)

    transaction do
      before = self.theme
      if theme != before
        save! if new_record?
        update!(theme:)
        track_event :theme_changed, prov:, source:, particulars: { before:, after: theme }
      end
    end

    self
  end

  # Gives a page a number key (Atalhos, O-09), or none when `number` is nil. A page the owner had given that number
  # loses it, so no two pages share a key; a page that only had it by default loses it too (Nav.entries). The page is
  # one the nav lists now, by its key; a key set for an extension's page stays while the extension is off, so it never
  # moves.
  def set_number_key(page, number, prov: nil, source: nil)
    require_owner_gate(:number_keys_changed, :number_keys_owner_only)
    page = refuse_unknown_page(page)
    number = number.to_s.presence
    refuse_to(:number_keys_changed, :number_invalid, field: :number, value: number) unless number.nil? || Nav::KEY_ORDER.include?(number)

    keys = number_keys.to_h { |other, held| [ other, (held unless number && held == number) ] }
    arrange_number_keys(keys.merge(page => number), prov:, source:)
  end

  # Gives a page back the key Brain gives it (its default), forgetting the one the owner set or cleared.
  def reset_number_key(page, prov: nil, source: nil)
    require_owner_gate(:number_keys_changed, :number_keys_owner_only)
    arrange_number_keys(number_keys.except(refuse_unknown_page(page)), prov:, source:)
  end

  # Every page's key the owner set, at once: what a change and its undo write. A change that changes nothing records
  # nothing.
  def arrange_number_keys(keys, prov: nil, source: nil)
    require_owner_gate(:number_keys_changed, :number_keys_owner_only)
    keys = keys.to_h.transform_keys(&:to_s)

    transaction do
      before = number_keys.to_h

      if keys != before
        save! if new_record?
        update!(number_keys: keys)
        track_event :number_keys_changed, prov:, source:, particulars: { before:, after: keys }
      end
    end
  end

  private
    def relayed_consent?(quote)
      quote.to_s.squish.downcase == TYPED_CONSENT
    end

    def refuse_unknown_page(page)
      page = page.to_s
      refuse_to(:number_keys_changed, :page_unknown, field: :page, value: page.first(60)) unless Nav.entries.any? { it.key == page } || number_keys.key?(page)
      page
    end

    def number_keys_are_pages_to_numbers
      valid = number_keys.is_a?(Hash) && number_keys.all? { |page, number| page.is_a?(String) && (number.nil? || Nav::KEY_ORDER.include?(number)) }
      valid &&= number_keys.values.compact.then { it.uniq.size == it.size }
      errors.add(:number_keys, :invalid) unless valid
    end

    def export_defaults_are_a_hash
      errors.add(:export_defaults, :invalid) unless export_defaults.is_a?(Hash)
    end
end

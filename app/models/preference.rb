# The owner's preferences: the theme, export defaults and similar, developer mode (N-06, spec/11 §8) and the number
# keys he set on Atalhos (O-09). One row.
class Preference < ApplicationRecord
  include Eventable, Refusable
  include AgentLimits

  # `auto` follows the operating system until the owner picks one of the two daisyUI themes.
  THEMES = %w[ auto brain brain-dark ].freeze
  # Why there is no switch (Brain::Launcher::LoginStart#elsewhere), in the words of each.
  LOGIN_START_ELSEWHERE = { none: :login_start_none, other: :login_start_other, unreadable: :login_start_unreadable }.freeze

  # The word the owner types to turn developer mode on (N-06), as an approval's literal answer is typed (D-06).
  TYPED_CONSENT = "ok"

  # Where `export_defaults`, the bag of what is his and has no column, says that the keys of one letter are off. On, it says nothing.
  LETTER_KEYS = "letter_keys"

  # Turning developer mode on suspends the hard rules for native extensions, so it is the owner's alone, in person or
  # relayed with his typed "ok". Turning it off gives the guarantees back, and anyone present may; no undo turns it on
  # again for him, so that has no inverse (ADR-0003).
  acts :developer_mode_enabled, as: :owner_act, withdraws: true, undo: ->(_event, prov: nil, source: nil, **) { turn_off_developer_mode(prov:, source:) }
  acts :developer_mode_disabled, as: :fact, irreversible: "turning it on again takes the owner's typed ok"

  # Which page opens with which number is the owner's own arrangement (O-09): he changes it in person, or an agent
  # relays his words; its inverse puts the keys back as they were.
  acts :number_keys_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { arrange_number_keys(event.particulars["before"], prov:, source:) }

  # Whether a key of one character acts by itself (WCAG 2.1.4, P10-02c) is the owner's as well, and its undo is the switch as it was.
  acts :letter_keys_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { set_letter_keys(event.particulars.fetch("before"), prov:, source:) }

  # The theme is the owner's look of his own Brain: in person or relayed, and back to the one before on undo.
  acts :theme_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { set_theme(event.particulars["before"], prov:, source:) }

  # Auto-sync's settings (Rotina, P4-11a) are the owner's: in person or relayed with his words, never an agent alone and
  # never the routine itself; the undo puts them back as they were.
  acts :auto_sync_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { arrange_auto_sync(event.particulars.fetch("before"), prov:, source:) }

  # Where the copies of everything go is chosen by the owner himself, at the screen (Brain 2's #235, ADR-0025): an agent that
  # relays him cannot, and neither can it bring an earlier folder back, as the undo asks for the same.
  acts :backup_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { arrange_backup(event.particulars.fetch("before"), prov:, source:) }

  # The folder the exports go to is his in person too (P6-03 part c, ADR-0025's reading): no agent names a path.
  acts :export_folder_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { arrange_export_folder(event.particulars["folder_before"], prov:, source:) }

  # Whether Brain opens when he logs in to the computer (A máquina, P8-04f) is his in person as well: it changes the
  # computer, not a record, and is kept beside the data (Brain::Launcher::LoginStart), so the installer can read it.
  acts :login_start_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { set_login_start(event.particulars.fetch("before"), prov:, source:) }

  validates :theme, inclusion: { in: THEMES }
  validate :export_defaults_are_a_hash
  validate :number_keys_are_pages_to_numbers
  validate :auto_sync_are_settings

  def self.current
    order(:id).first || new
  end

  # `typed` is what the owner typed in the gate's dialog, read as the gate reads it (Gate.typed_consent?: the ASCII spaces
  # at either end go, the case stays); an agent relaying him passes his words as the quote, in any case and spacing.
  # Anything but "ok" changes nothing.
  def turn_on_developer_mode(typed: nil, prov: nil, source: nil)
    Demo.refuse_inside
    unless Current.relaying? ? relayed_consent?(Current.quote) : Gate.typed_consent?(typed)
      raise Brain::Error::GateRequired, I18n.t("preferences.refusals.developer_mode_typed", action: "preference_developer_mode_enabled")
    end

    transaction do
      update!(developer_mode: true)
      # In parentheses: a call that ended in `source:` would take the next line for its value.
      track_event(:developer_mode_enabled, prov:, source:)
      Extension::Natives.developer_mode_on
    end
  end

  # Every native extension goes off with it, and nothing native loads at the next start (Extension::Natives).
  def turn_off_developer_mode(prov: nil, source: nil)
    transaction do
      update!(developer_mode: false)
      track_event(:developer_mode_disabled, prov:, source:)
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

  # Whether letters, digits and signs act by themselves, as Brain comes. Off, only Tab, Enter, Esc, the arrows, Space and what goes
  # with ⌘ or Ctrl do (helpers/keyboard_helpers.js), and no control says a key that does nothing (HotkeysHelper).
  def letter_keys?
    !export_defaults.is_a?(Hash) || export_defaults[LETTER_KEYS] != false
  end

  # Atalhos' switch. A change that changes nothing records nothing; the activity says which way it went (activities.variants,
  # preference_letter_keys_changed after).
  def set_letter_keys(on, prov: nil, source: nil)
    require_owner_gate(:letter_keys_changed, :letter_keys_owner_only)

    transaction do
      before = letter_keys?
      if on != before
        save! if new_record?
        update!(export_defaults: on ? export_defaults.except(LETTER_KEYS) : export_defaults.merge(LETTER_KEYS => false))
        track_event :letter_keys_changed, prov:, source:, particulars: { before:, after: on }
      end
    end

    self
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

  # Turns Auto-sync on or off (`enabled`), its catch-up after sleep (`catch_up`), or what it takes out of his calendar by itself
  # (`remove_closed`, P-11); `nil` leaves one as it is.
  # The owner's, in person or relayed. A change that changes nothing records nothing.
  def change_auto_sync(enabled: nil, catch_up: nil, remove_closed: nil, prov: nil, source: nil)
    arrange_auto_sync(AutoSync::Settings.new(auto_sync).with(enabled:, catch_up:, remove_closed:), prov:, source:)
  end

  # Adds a time the routine runs ("HH:MM", the machine's zone), once, up to AutoSync::Settings::TIMES_MAX of them.
  def add_auto_sync_time(time, prov: nil, source: nil)
    require_owner_gate(:auto_sync_changed, :auto_sync_owner_only)
    settings = AutoSync::Settings.new(auto_sync)
    time = time.to_s.squish
    refuse_to(:auto_sync_changed, :time_invalid, field: :time, value: time.first(20)) unless AutoSync::Settings::TIME.match?(time)
    refuse_to(:auto_sync_changed, :time_taken, field: :time, value: time) if settings.times.include?(time)
    refuse_to(:auto_sync_changed, :times_full, field: :time, max: AutoSync::Settings::TIMES_MAX) if settings.times.size >= AutoSync::Settings::TIMES_MAX

    arrange_auto_sync(settings.with(times: (settings.times + [ time ]).sort), prov:, source:)
  end

  # Takes a time away; a time the owner never set is refused, as nothing would change.
  def remove_auto_sync_time(time, prov: nil, source: nil)
    require_owner_gate(:auto_sync_changed, :auto_sync_owner_only)
    settings = AutoSync::Settings.new(auto_sync)
    time = time.to_s.squish
    refuse_to(:auto_sync_changed, :time_unknown, field: :time, value: time.first(20)) unless settings.times.include?(time)

    arrange_auto_sync(settings.with(times: settings.times - [ time ]), prov:, source:)
  end

  # Auto-sync's settings at once: what a change and its undo write (AutoSync::Settings#state, or the settings themselves).
  # A change that changes nothing records nothing.
  def arrange_auto_sync(after, prov: nil, source: nil)
    require_owner_gate(:auto_sync_changed, :auto_sync_owner_only)
    write_auto_sync((after.is_a?(AutoSync::Settings) ? after : AutoSync::Settings.new(after)).state, prov:, source:)
  end

  # Auto-sync as a restore is to leave it: the system's own step (Backup::Restore::Closing), nobody else's.
  def keep_auto_sync(state, source:)
    require_owner_gate(:auto_sync_changed, :auto_sync_owner_only) unless Current.voice == "system"
    write_auto_sync(AutoSync::Settings.new(state).state, prov: nil, source:)
  end

  # Backup's form (Configurações › Backup): the folder as the owner typed it, judged on the disk before anything is kept.
  def change_backup(folder:, weekday:, time:, keep:, prov: nil, source: nil)
    refuse_unless_in_person(:backup_changed, :backup_in_person)
    bag = { "weekday" => Integer(weekday.to_s, 10, exception: false), "time" => time.to_s, "keep" => Integer(keep.to_s, 10, exception: false) }
    raise Backup::Refused, :settings_invalid unless Backup::Settings.valid?(bag)

    arrange_backup(Backup::Settings.new(bag.merge("folder" => Backup::Folder.choose(folder).stored)), prov:, source:)
  end

  # The backup's folder, day, time and number of copies at once: what the page's form and an undo write. The folder is one
  # Backup::Folder already judged; an undo puts back the one before even when it is gone now, and the page says so. A change
  # that changes nothing records nothing.
  def arrange_backup(after, prov: nil, source: nil)
    refuse_unless_in_person(:backup_changed, :backup_in_person)
    write_backup(after.is_a?(Backup::Settings) ? after : Backup::Settings.new(after), prov:, source:)
  end

  # Where and when the copies are made as he last set it: the system's own step after a restore (Backup::Restore::Closing),
  # nobody else's.
  def keep_backup(state, source:)
    refuse_unless_in_person(:backup_changed, :backup_in_person) unless Current.voice == "system"
    write_backup(Backup::Settings.new(state), prov: nil, source:)
  end

  # The exports' folder as he typed it, judged on the disk; nothing typed is Brain's own again. What was exported before
  # stays where it is.
  def change_export_folder(text, prov: nil, source: nil)
    refuse_unless_in_person(:export_folder_changed, :export_folder_in_person)
    arrange_export_folder(Export::Folder.choose(text).stored, prov:, source:)
  end

  # A folder already judged; an undo puts back the one before even when it is gone now, and the next export says so.
  def arrange_export_folder(folder, prov: nil, source: nil)
    refuse_unless_in_person(:export_folder_changed, :export_folder_in_person)

    transaction do
      before = Export::Defaults.current
      if folder != before.folder
        write_exports(before.with(folder:))
        track_event :export_folder_changed, prov:, source:, particulars: { folder_before: before.folder, folder_after: folder }
      end
    end
  end

  # The computer changes last, so a refusal of the system records nothing. A Brain that no login opens (a checkout, a
  # preview, a second data folder) has no such switch. Asked for what the file and the system both already say, it does and
  # records nothing; when only one of them says it, it asks the system again.
  def set_login_start(on, prov: nil, source: nil)
    refuse_unless_in_person(:login_start_changed, :login_start_in_person)
    login_start = Health::Checks.machine.login_start
    elsewhere = login_start ? login_start.elsewhere : :none
    refuse_to(:login_start_changed, LOGIN_START_ELSEWHERE.fetch(elsewhere)) if elsewhere
    return if login_start.settled?(on)

    transaction do
      save! if new_record?
      track_event :login_start_changed, prov:, source:, particulars: { before: login_start.on?, after: on }
      unless login_start.change(on)
        Rails.logger.warn "brain: the system refused to change whether Brain opens at login (asked: #{on ? "on" : "off"})"
        refuse_to(:login_start_changed, :login_start_refused)
      end
    end
  end

  private
    def write_exports(bag)
      save! if new_record?
      update!(export_defaults: export_defaults.merge(Export::Defaults::KEY => bag))
    end

    def write_backup(after, prov:, source:)
      transaction do
        before = Backup::Settings.new(export_defaults[Backup::Settings::KEY])

        if after.state != before.state
          since = after.same_schedule?(before) ? before.since : Time.current.utc.iso8601
          save! if new_record?
          update!(export_defaults: export_defaults.merge(Backup::Settings::KEY => after.state.merge("since" => since).compact))
          Backup.door_setting&.follow_folder(from: Backup.declaration(before), to: Backup.declaration(after))
          track_event :backup_changed, prov:, source:, particulars: { before: before.state, after: after.state }
        end
      end
    end

    def write_auto_sync(after, prov:, source:)
      transaction do
        before = AutoSync::Settings.new(auto_sync).state

        if after != before
          save! if new_record?
          update!(auto_sync: after)
          track_event :auto_sync_changed, prov:, source:, particulars: { before:, after: }
        end
      end
    end

    def refuse_unless_in_person(verb, key)
      unless Current.voice == "owner"
        raise Brain::Error::ForbiddenPresence, I18n.t(key, scope: self.class.refusal_scope, action: "preference_#{verb}")
      end
    end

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
      errors.add(:export_defaults, :invalid) unless export_defaults.is_a?(Hash) && Backup::Settings.valid?(export_defaults[Backup::Settings::KEY]) &&
        Export::Defaults.valid?(export_defaults[Export::Defaults::KEY]) && export_defaults[LETTER_KEYS].in?([ nil, false ]) && AgentLimits.valid?(export_defaults[AgentLimits::KEY])
    end

    def auto_sync_are_settings
      errors.add(:auto_sync, :invalid) unless AutoSync::Settings.valid?(auto_sync)
    end
end

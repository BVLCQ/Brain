# A native local extension's row (N-06, spec/11 §8): kind `native_local`, made the first time it is turned on. Its code
# loads only at a start of Brain, after a check in a throwaway process, so the switch every other extension uses refuses
# it (Switchable#turn_on): Extension::Natives checks it first and calls `turn_on_native`, which switches only it, from the
# manifest in its folder, since its own is in the registry only once a start has loaded it.
module Extension::Native
  extend ActiveSupport::Concern

  KIND = "native_local"

  included do
    scope :native, -> { where(kind: KIND) }
  end

  class_methods do
    # The row of the native extension a manifest names, made the first time the owner turns it on, before its check, so a
    # failed check has a row to say why on. It is made off and records no event: nothing about the extension changed
    # yet, and its first fact is the `extension_enabled` that follows a passed check (turn_on_native), or none.
    def native_row_for!(manifest)
      find_or_create_by!(name: manifest.name) do |row|
        row.kind = KIND
        row.version = manifest.version
        row.source = Brain::NativeExtensions::FOLDER
      end
    end

    # A native that went off comes back by its own switch alone, with its check (Event::Undoable.held_up), and one the catalog removed by
    # nothing while it is listed: its Desfazer, which could only refuse, is not offered.
    def undo_held_up(events, **)
      off = events.select { it.action.extension_disabled? }
      off.any? ? natives_among(off) | Extension::Catalog.holding_off(off) : []
    end

    # A removed one is refused by its turn_on, in the catalog's words.
    def refuse_undo_of(event, **)
      raise Brain::Extensions::Refused.new(:native_unchecked, field: "name", extension: event.particulars["extension"]) if event.action.extension_disabled? && natives_among([ event ]).any?
    end

    private
      def natives_among(events) = events.select { native.ids.include?(it.eventable_id) }
  end

  def native?
    kind == KIND
  end

  # Why its last start or check left it off. What a start of before #375 wrote on the row may be a text it never looked up.
  def last_error
    failed_at_registration = I18n.t(Brain::NativeExtensions::REGISTER_FAILED, scope: "native_extensions.reasons")
    super&.then { it.start_with?(failed_at_registration) ? Brain::NativeExtensions.retold(it) : it }
  end

  # Switches it on, once checked. What it requires must be on already: the owner turns that on first, as each extension
  # of a native's chain is judged on its own.
  def turn_on_native(manifest, prov: nil, source: nil)
    if (missing = manifest.requires.keys.find { self.class.on.where(name: it).none? })
      raise Brain::Extensions::Refused.new(:native_requires, field: "name", extension: name, other: missing)
    end

    transaction do
      update!(version: manifest.version, last_error: nil, saved_state: saved_state.merge("api" => manifest.requires_brain))
      switch_on(required_by: name, prov:, source:) unless enabled
    end
  end

  # Switches it off: with whatever needs it, when its code is loaded (its manifest in the registry); only it otherwise.
  def turn_off_native(prov: nil, source: nil)
    if manifest
      turn_off(prov:, source:)
    elsif enabled
      transaction { switch_off(dependency: name, prov:, source:) }
    end
  end

  # Takes it off as the boot or a check found it (the code did not load, or failed its check): an `extension_disabled`
  # that says why, its state and data kept. One already off only keeps the reason.
  def fail_native(error, prov: "sistema", source: nil)
    transaction do
      if enabled
        update!(enabled: false, last_error: error)
        track_event :disabled, prov:, source:, particulars: { extension: name, failed: true }
      else
        # The last check's words, overwritten by the next one: bookkeeping, not a fact of its own.
        update_columns(last_error: error, updated_at: Time.current)
      end
    end
  end
end

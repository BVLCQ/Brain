# The events of a phone's way an extension gives (ADR-0035 item 10). What turns it on and off is Phone::Way.
module Extension::PhoneWay
  extend ActiveSupport::Concern

  included do
    # Every way an extension goes off, or away: its switch, a native that did not load, developer mode, the catalog, its removal. What
    # writes the row alone says it itself (Backup::Restore::Closing).
    after_commit(-> { Phone::Way.left_by(name) }, unless: -> { persisted? && enabled? })

    acts :phone_way_opened, as: :owner_act, undo: ->(_event, **) { Phone::Way.turn_off }
    acts :phone_way_closed, as: :fact, irreversible: "a door that closed opens again by his hand alone, at the computer"
  end

  # `accepted` is what he was asked to accept before it opened, in the extension's own words of it (Phone::Look::Accept).
  def phone_way_opened(address, accepted: nil)
    track_event :phone_way_opened, particulars: { extension: name, address:, accepted: }.compact
  end

  # `why` is the problem that made Brain close it by itself, in the extension's words.
  def phone_way_closed(address, why: nil)
    track_event :phone_way_closed, particulars: { extension: name, address:, why: }.compact
  end

  # What he accepted the last time the way opened with something to accept.
  def phone_way_accepted
    events.where(action: "extension_phone_way_opened").order(id: :desc).filter_map { it.particulars["accepted"] }.first
  end
end

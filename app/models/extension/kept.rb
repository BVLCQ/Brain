# What a removed extension left under its name (R14, ADR-0030 item 58): its records stay, and the next extension of that name is the one that
# reads and changes them (ExtensionRecord.of), whoever wrote it. So before one is installed he is told how many there are and where the one
# that kept them came from; and when that is not the place this one comes from, or nobody knows, his press needs a box that he ticks.
#
# Nil while there is a row: what he has already keeps its own.
Extension::Kept = Data.define(:count, :earlier, :here) do
  # `here` is the place the new one comes from, as Extension::Installable#place says one.
  def self.of(name, here)
    return if Extension.exists?(name:)

    count = ExtensionRecord.where(extension: name).count
    new(count:, earlier: place_of_the_last(name), here:) if count.positive?
  end

  # The place of the last extension that had the name; nil when Brain did not install it, whatever it had installed under the name before.
  def self.place_of_the_last(name)
    events = Event.where(eventable_type: Extension.polymorphic_name).order(id: :desc)
    last = events.where("json_extract(particulars, '$.extension') = ?", name).pick(:eventable_id)
    Extension::Installable.place_in(events.where(eventable_id: last)) if last
  end
  private_class_method :place_of_the_last

  def same_place? = earlier == here

  # What of it his press has back.
  def shown = [ count, earlier ]
end

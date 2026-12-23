json.data do
  json.captured @drop.captured.map { it.original.code }
  %w[ duplicates restored changed ].each { |list| json.set! list, @lists.dig(list, "items")&.pluck("code") || [] }
  # The event that discarded each one: undoing it (events.undo) brings the original back to the inbox.
  json.discarded @lists.dig("discarded", "items")&.map { it.slice("code", "event") } || []
  %w[ skipped withheld forked empty missing no_room failed left_behind parked ].each { |list| json.set! list, @lists.dig(list, "items") || [] }
  # The moved files that `events.undo` cannot take back to their disk.
  json.one_way @drop.one_way
  json.hidden @drop.hidden
  json.counts @lists.transform_values { it["count"] }
end
json.summary @summary

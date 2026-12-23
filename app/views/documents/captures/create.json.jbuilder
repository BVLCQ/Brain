json.data do
  json.captured @drop.captured.map { it.original.code }
  %w[ duplicates restored changed ].each { |list| json.set! list, @lists.dig(list, "items")&.pluck("code") || [] }
  %w[ skipped withheld missing failed ].each { |list| json.set! list, @lists.dig(list, "items") || [] }
  json.hidden @drop.hidden
  json.counts @lists.transform_values { it["count"] }
end
json.summary @summary

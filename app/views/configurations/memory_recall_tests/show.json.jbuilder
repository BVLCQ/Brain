json.ok true
json.data @recall.as_json
json.summary @recall.none? ? t(".none") : t(".found", count: @recall.parts.size)

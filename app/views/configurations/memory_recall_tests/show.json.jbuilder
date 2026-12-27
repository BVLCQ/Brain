json.ok true
json.data @recall.as_json
json.summary @recall.none? ? (@recall.unread? ? t("memory.recall.unread") : t(".none")) : t(".found", count: @recall.parts.size)

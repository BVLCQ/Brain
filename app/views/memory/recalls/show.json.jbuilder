json.data @recall.as_json
json.summary @recall.none? ? t(@recall.unread? ? "memory.recall.unread" : "memory.recall.none") : t("memory.recall.summary", count: @recall.parts.size)

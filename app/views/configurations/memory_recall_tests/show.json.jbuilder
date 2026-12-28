json.ok true
json.data @recall.as_json
json.summary @recall.none? ? (@recall.no_answer == "none" ? t(".none") : t("memory.recall.#{@recall.no_answer}")) : t(".found", count: @recall.parts.size)

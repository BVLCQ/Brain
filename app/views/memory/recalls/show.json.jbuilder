json.data @recall.as_json
json.summary @recall.none? ? t("memory.recall.#{@recall.no_answer}") : @recall.summary

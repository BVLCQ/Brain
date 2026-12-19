json.data { json.models @models.map(&:as_json) }
json.summary t("memory.mental_models.index.summary", count: @models.size)

json.data @result
json.summary t("memory.mental_models.sync.summary", created: @result["created"].size, kept: @result["kept"].size, removed: @result["removed"].size)

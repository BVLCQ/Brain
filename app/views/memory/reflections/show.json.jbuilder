json.data @reflection.as_json
json.summary @reflection.none? ? t("memory.reflection.#{@reflection.state}") : t("memory.reflection.summary")

json.data @dossier.as_json
json.summary t("memory.dossier.summary", code: @dossier.code, decisions: @dossier.decisions.size, wins: @dossier.wins.size, excerpts: @dossier.excerpts.size)

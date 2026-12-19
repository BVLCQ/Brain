json.data do
  json.repositories @readings do |reading|
    json.name reading["name"].to_s
    json.outcome reading["outcome"].to_s
    json.commits reading["commits"].to_i
    json.full reading["full"] == true
    json.snapshot reading["snapshot"]
    json.fetched reading["fetched"] == true
    json.fetch_error reading["fetch_error"]
    json.empty reading["empty"] == true
    json.error reading["error"]
  end
end
counts = @readings.map { it["outcome"] }.tally
json.summary @readings.empty? ? t("sources.repository_fetches.summary.none") :
  t("sources.repository_fetches.summary.done", count: @readings.size, news: counts.fetch("novidades", 0),
    quiet: counts.fetch("sem_novidade", 0), failed: counts.fetch("falhou", 0))

json.data do
  json.now @now.in_time_zone(Current.zone).iso8601
  json.sources @read do |source|
    since = source.since(@now)&.in_time_zone(Current.zone)

    json.kind source.kind
    json.key source.key
    json.target source.target
    json.extension source.extension
    json.window source.window
    json.read_on_change source.read_on_change?
    json.since since&.iso8601
    json.epoch since&.to_i
    json.jql since&.strftime("%Y/%m/%d %H:%M")
    json.hours since && ((@now - since) / 1.hour).ceil
    json.why t(source.since_reason(@now), scope: "sources.readings.why", window: source.window,
      last: source.last_pulled_at&.in_time_zone(Current.zone)&.strftime("%Y-%m-%d %H:%M"))
    json.read_tools @in_round ? AutoSync::Connectors.tools_of(source, @agent) : source.tools_for(@agent)
    json.last_pulled_at source.last_pulled_at&.in_time_zone(Current.zone)&.iso8601
    json.consecutive_failures source.consecutive_failures
    json.last_error source.last_error
  end
  json.left_out @left_out do |source|
    json.kind source.kind
    json.key source.key
    json.extension source.extension
    json.reason !source.enabled ? "desligada" : (source.extension ? "extensao_desligada" : "sem_extensao")
  end
end
json.summary [ t("sources.readings.summary", count: @read.size), (t("sources.readings.left_out", count: @left_out.size) if @left_out.any?) ].compact.join(" ")

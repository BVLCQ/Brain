json.data do
  json.source do
    json.kind @source.kind
    json.key @source.key
    json.last_pulled_at @source.last_pulled_at&.in_time_zone(Current.zone)&.iso8601
    json.consecutive_failures @source.consecutive_failures
    json.last_error @source.last_error
    json.failing @source.failing?
  end
end
json.summary [ t(params[:outcome], scope: "sources.reports.summary", key: @source.key, count: @source.consecutive_failures),
  (t("sources.reports.summary.escalated") if @source.failing?) ].compact.join(" ")

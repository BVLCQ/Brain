json.data do
  json.items @items
  json.count @items.size
end
json.summary t("command_probes.summaries.listed", count: @items.size)

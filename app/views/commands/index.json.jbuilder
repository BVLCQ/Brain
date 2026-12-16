json.data do
  json.commands @entries.map(&:as_json)
end
json.summary t(".summary", count: @entries.size)

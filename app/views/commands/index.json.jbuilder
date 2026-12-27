json.data do
  json.commands @entries.map(&:as_json)
  json.skills @skills
end
json.summary t(".summary", count: @entries.size)

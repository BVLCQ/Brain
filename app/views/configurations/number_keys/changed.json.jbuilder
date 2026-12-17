json.data do
  json.number_keys @entries do |entry|
    json.page entry.key
    json.number entry.number
    json.default entry.default
    json.owner_set @owner_keys.key?(entry.key)
  end
end
json.summary summary

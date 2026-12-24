json.ok true
json.data do
  json.cost @overview.cost.as_json
  json.documents do
    json.total @overview.documents.total
    json.by_bank @overview.documents.by_bank
  end
  json.server @overview.server.to_h
end
json.summary @overview.server.note

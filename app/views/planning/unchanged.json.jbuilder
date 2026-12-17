json.data do
  json.set! node.model_name.element do
    json.partial! "planning/node", node:
  end
  json.changed false
end
json.summary t("planning.writes.unchanged", code: node.code)

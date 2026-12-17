json.data do
  json.narrative do
    json.kind @narrative.kind
    json.written_on @narrative.written_on
    json.length @narrative.body.length
  end
end
json.summary t("narratives.create.done", kind: t(@narrative.kind, scope: "narratives.kinds"))

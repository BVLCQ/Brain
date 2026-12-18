json.data do
  json.code @original.code
  json.key @original.key
  json.kind @original.kind
  json.outcome @outcome
  json.changed @outcome == :saved
  json.filename @original.file.filename.to_s
end
json.summary t(@outcome, scope: "documents.pipeline.snapshot", code: @original.code, key: params[:source_key].to_s.truncate(200))

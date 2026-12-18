json.data do
  json.original @original.code
  json.kind @artifact.kind
  json.title @artifact.title
  json.people @artifact.people.map(&:slug)
  json.projects @artifact.project_codes
  json.deliverable @artifact.deliverable_code
  json.occurred_on @artifact.occurred_on
  json.text_characters @original.extracted_text.to_s.length
  json.status @original.status
end
json.summary t("documents.pipeline.artifact", code: @original.code, title: @artifact.title.truncate(80))

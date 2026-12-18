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
  json.facts @facts do |fact|
    json.command fact.command
    json.data fact.data
    json.summary fact.summary
    json.warnings fact.warnings if fact.warnings.present?
  end
end
json.summary t("documents.pipeline.artifact", count: @facts.size, code: @original.code, title: @artifact.title.truncate(80))

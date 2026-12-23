json.data do
  json.code @proposal.code
  json.status @proposal.status
  json.kind @proposal.kind
  json.summary @proposal.summary
  json.target @proposal.target&.code || @proposal.target_code
  json.into @proposal.into&.code
  json.evidence @proposal.evidence
  json.newly_proposed @outcome == :proposed
  json.evidence_added @outcome == :added
end
json.summary t(@outcome, scope: "proposals.create", code: @proposal.code)

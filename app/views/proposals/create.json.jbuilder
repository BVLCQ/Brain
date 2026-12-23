json.data do
  json.code @proposal.code
  json.status @proposal.status
  json.kind @proposal.kind
  json.summary @proposal.summary
  json.target @proposal.target&.code || @proposal.target_code
  json.into @proposal.into&.code
  json.evidence @proposal.evidence
  json.newly_proposed @newly_proposed
end
json.summary t(@newly_proposed ? "proposals.create.proposed" : "proposals.create.already_open", code: @proposal.code)

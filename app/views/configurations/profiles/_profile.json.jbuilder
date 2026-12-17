json.(profile, :name, :role, :email, :about)
if profile.proposal
  json.proposal do
    json.changes profile.proposal["changes"]
    json.(profile.proposal, "prov", "source", "by", "on")
  end
else
  json.proposal nil
end

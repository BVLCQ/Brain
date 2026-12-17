json.data do
  json.merged @record.slug
  json.person { json.partial! "people/person", person: @survivor.reload }
end
json.summary t("forms.people.merge.done", from: @record.name, into: @survivor.name)

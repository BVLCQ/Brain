json.data do
  json.person { json.partial! "people/person", person: @person }
end
json.summary t(".summary", name: @person.name, slug: @person.slug)

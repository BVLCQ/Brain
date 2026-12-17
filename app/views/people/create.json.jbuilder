json.data do
  json.person { json.partial! "people/person", person: @person }
end
json.summary t("forms.people.add.done", name: @person.name)

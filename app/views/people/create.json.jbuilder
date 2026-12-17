json.data do
  json.person do
    json.slug @person.slug
    json.name @person.name
    json.role @person.role
    json.relation @person.relation
    json.email @person.email.presence
    json.aliases @person.aliases.map(&:name)
  end
end
json.summary t("forms.people.add.done", name: @person.name)

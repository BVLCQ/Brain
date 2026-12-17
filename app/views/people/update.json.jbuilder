json.data do
  json.person { json.partial! "people/person", person: @person }
end
json.summary t("forms.people.update.done", name: @person.name)
json.warnings @warnings if @warnings.any?

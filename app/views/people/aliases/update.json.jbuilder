json.data do
  json.person { json.partial! "people/person", person: @record }
end
json.summary t("forms.people.alias.done", name: @record.name)
json.warnings(@shared.map { |name, slugs| t("forms.people.alias.shared", alias: name, people: slugs.join(", ")) }) if @shared.any?

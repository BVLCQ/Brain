json.data do
  json.deliverable { json.partial! "deliverables/deliverable", deliverable: @deliverable }
end
json.summary t("forms.plan.add_deliverable.done", code: @deliverable.code)

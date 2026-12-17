json.data do
  json.deliverable do
    json.code @deliverable.code
    json.project @deliverable.project.code
    json.title @deliverable.title
    json.state @deliverable.state
    json.due_on @deliverable.due_on
    json.weight @deliverable.weight
  end
end
json.summary t("forms.plan.add_deliverable.done", code: @deliverable.code)

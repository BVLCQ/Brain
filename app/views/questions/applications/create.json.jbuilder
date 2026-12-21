json.data do
  json.code @question.code
  json.status @question.status
  json.how @question.how
end
json.summary t("questions.applications.create.applied", code: @question.code)

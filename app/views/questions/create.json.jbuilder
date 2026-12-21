json.data do
  json.code @question.code
  json.status @question.status
  json.text @question.text
  json.kind @question.kind
  json.options @question.options
  json.context @question.context
  json.run @question.run
  json.newly_asked @question.newly_asked?
end
json.summary t(@question.newly_asked? ? "questions.create.asked" : "questions.create.already_open", code: @question.code, status: @question.status)

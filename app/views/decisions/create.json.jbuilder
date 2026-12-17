json.data do
  json.decision { json.partial! "decisions/decision", decision: @decision }
end
json.summary t("forms.decisions.add.done", code: @decision.code)

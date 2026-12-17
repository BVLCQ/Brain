json.data do
  json.decision { json.partial! "decisions/decision", decision: @record.reload }
  json.successor { json.partial! "decisions/decision", decision: @successor } if @successor
end
json.summary @successor ? t("forms.decisions.supersede.done", code: @record.code, by: @successor.code) : t("forms.decisions.supersede.retired", code: @record.code)

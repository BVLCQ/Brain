json.data do
  json.win do
    json.code @win.code
    json.title @win.title
    json.ref @win.ref&.code
    json.result @win.result
    json.impact @win.impact
    json.evidence @win.evidence
    json.delivered_on @win.delivered_on
  end
end
json.summary t("forms.deliveries.record.done", code: @win.code)

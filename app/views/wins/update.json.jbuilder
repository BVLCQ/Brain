json.data do
  json.win { json.partial! "wins/win", win: @win }
end
json.summary t("forms.deliveries.revise.done", code: @win.code)

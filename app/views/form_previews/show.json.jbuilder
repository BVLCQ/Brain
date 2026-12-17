json.data do
  json.kind @preview.kind
  json.text @preview.text
  json.status @preview.status
  json.value @preview.value
  json.label @preview.label
end
json.summary @preview.label

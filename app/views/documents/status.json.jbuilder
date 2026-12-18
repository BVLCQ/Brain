json.data do
  json.code @original.code
  json.status @original.status
  json.discard_reason @original.discard_reason
end
json.summary summary

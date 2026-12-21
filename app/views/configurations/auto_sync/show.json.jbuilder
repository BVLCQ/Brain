json.data do
  json.enabled @settings.enabled
  json.catch_up @settings.catch_up
  json.times @settings.times
end
json.summary summary

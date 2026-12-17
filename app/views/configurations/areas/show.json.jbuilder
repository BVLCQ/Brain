json.data do
  json.area do
    json.(@area, :slug, :name, :aliases, :note)
  end
end
json.summary summary

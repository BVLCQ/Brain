json.data do
  json.run do
    json.id @run.id
    json.code @run.code
    json.state @run.state
    json.path run_path(@run)
  end
end
json.summary summary

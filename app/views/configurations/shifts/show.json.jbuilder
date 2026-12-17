json.data do
  json.shifts @shifts do |shift|
    json.(shift, :weekday, :start_time, :end_time)
  end
end
json.summary summary

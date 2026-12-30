json.data do
  json.on @phones.way.present?
  json.phones @phones.devices do |device|
    json.name device.name
    json.kind device.kind
    json.status phone_standing(device)
    json.since device.created_at.in_time_zone(Current.zone).iso8601
    json.last_use device.last_used_at&.in_time_zone(Current.zone)&.iso8601
    json.ends device.session_ends_at&.in_time_zone(Current.zone)&.iso8601 if device.let_in?
  end
end
json.summary t("configurations.phone_devices.index.summary", count: @phones.devices.count(&:let_in?))

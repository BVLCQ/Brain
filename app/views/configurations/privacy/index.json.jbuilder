json.data do
  json.entries @entries do |entry|
    json.when entry.created_at.in_time_zone(Current.zone).iso8601
    json.purpose entry.purpose
    json.allowed entry.allowed
    json.bytes_out entry.bytes_out
    json.payload_class entry.payload_class
    if entry.door_run?
      json.door entry.door
      json.kind entry.kind
      json.digest entry.payload_digest
      json.presence entry.presence
      json.agent entry.harness&.name
      json.tools entry.tools
      json.approval entry.approval&.id
    else
      json.host entry.host
      json.classification entry.classification
    end
  end
end
json.summary t("configurations.privacy.index.summary", count: @entries.size, max: Configurations::PrivacyController::LIMIT)

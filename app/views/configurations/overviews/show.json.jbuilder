json.data do
  json.profile do
    if @profile
      json.partial! "configurations/profiles/profile", profile: @profile
    else
      json.nil!
    end
  end
  json.areas @areas do |area|
    json.(area, :slug, :name, :aliases, :note)
  end
  json.shifts @shifts do |shift|
    json.(shift, :weekday, :start_time, :end_time)
  end
  json.sources @sources do |source|
    json.(source, :kind, :key, :window, :enabled, :read_tools)
  end
  json.repositories @repositories do |repository|
    json.name repository.name
  end
  json.doors @doors do |door|
    json.door door.door
    json.enabled door.enabled
  end
  json.agents @harnesses do |harness|
    json.agent harness.slug
    json.connected harness.connected?
    json.rules harness.held_rules do |held|
      json.rule held.rule
      json.allows held.grant.held.to_s
      json.question held.question&.code
      json.granted_on held.granted_on
    end
  end
  json.preferences do
    json.theme @preference.theme
    json.developer_mode @preference.developer_mode
  end
  json.number_keys @entries do |entry|
    json.page entry.key
    json.number entry.number
    json.default entry.default
    json.owner_set @preference.number_keys.key?(entry.key)
  end
  json.memory do
    json.mode @memory.mode
    json.keys(@slots.index_with { t(@keys_set.include?(MemorySetup.credential_key(it)) ? "set" : "missing", scope: "settings.secrets") })
  end
end
json.summary t("configurations.overviews.show.summary")

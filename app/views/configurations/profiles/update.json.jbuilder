json.data do
  json.profile do
    json.partial! "configurations/profiles/profile", profile: @profile
  end
end
json.summary t("configurations.profiles.update.done")

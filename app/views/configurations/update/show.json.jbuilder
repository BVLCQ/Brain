# What Atualização polls while an update runs: the job's steps and a signature the page compares to its own, so it
# redraws when a step resolves.
steps = @job&.fetch("steps", {}) || {}

json.ok true
json.data do
  json.installed Update.installed_version
  json.available @available&.fetch("version")
  json.running @running
  json.status @job&.fetch("status")
  json.reason @job&.fetch("reason")
  json.steps Brain::Updater::Job::STEPS do |name|
    json.step name
    json.state steps.dig(name, "state") || "pending"
  end
  json.signature update_signature(@job)
end

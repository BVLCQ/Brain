json.id run.id
json.kind run.kind
json.title run.title
json.status run.status
json.state run.state
json.attempts run.attempts
json.steps run.steps do |step|
  json.extract! step, :position, :key, :label, :state, :message
end
json.url run_url(run)

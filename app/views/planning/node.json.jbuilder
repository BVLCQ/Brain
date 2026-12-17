json.data do
  json.set! node.model_name.element do
    json.partial! "planning/node", node:
  end
  # The structural change this call made, when it made one (a declared progress shapes no tree).
  if (change = PlanChange.made_by(Current.recorded_event_ids).last)
    json.plan_change { json.partial! "planning/plan_change", change: }
  end
end
json.summary summary

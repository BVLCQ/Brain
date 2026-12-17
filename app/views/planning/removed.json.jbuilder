json.data do
  json.removed node.code
  json.plan_change { json.partial! "planning/plan_change", change: PlanChange.made_by(Current.recorded_event_ids).last }
end
json.summary t("planning.writes.removed", code: node.code)

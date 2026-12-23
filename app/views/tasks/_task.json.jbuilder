json.task do
  json.code task.code
  json.title task.title
  json.list task.list
  json.owner task.owner.slug
  json.status task.status
  json.column task.board_column if task.list == "mine"
  json.parked task.parked?
  json.priority task.priority
  json.due_on task.due_on
  json.due_suggested task.due_suggested?
  json.due_reason task.due_reason
  json.due_proposals task.due_proposals do |proposal|
    json.code proposal.code
    json.due_on proposal.due_on
    json.reason proposal.evidence
  end
  json.effort_minutes task.effort_minutes
  json.project task.project&.code
  json.deliverable task.deliverable&.code
  json.people task.people.map(&:slug)
  json.blocked_by task.blocked_by.map(&:code)
  json.link task.link
end

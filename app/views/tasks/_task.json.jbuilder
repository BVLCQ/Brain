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
  json.effort_minutes task.effort_minutes
  json.project task.project&.code
  json.deliverable task.deliverable&.code
  json.people task.people.map(&:slug)
  json.blocked_by task.blocked_by.map(&:code)
  json.link task.link
end

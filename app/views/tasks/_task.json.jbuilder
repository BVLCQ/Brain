json.task do
  json.code task.code
  json.title task.title
  json.list task.list
  json.owner task.owner.slug
  json.status task.status
  json.priority task.priority
  json.due_on task.due_on
  json.effort_minutes task.effort_minutes
  json.project task.project&.code
  json.deliverable task.deliverable&.code
  json.people task.people.map(&:slug)
  json.link task.link
end

json.data do
  json.goals @listing.goals do |goal|
    json.code goal.id
    json.title goal.title
    json.status goal.status
    json.horizon_on goal.horizon
    json.partial! "planning/standing", node: goal
    json.projects_total @listing.children_of(goal.id)
    json.projects goal.projects do |project|
      json.code project.id
      json.title project.title
      json.status project.status
      json.owner project.owner
      json.partial! "planning/standing", node: project
      json.late project.late.size
      if (due = project.next_due)
        json.next_due { json.code due.id; json.title due.title; json.due_on due.date }
      else
        json.next_due nil
      end
      json.last_activity_on project.last_activity
      json.deliverables_total @listing.children_of(project.id)
      json.deliverables project.deliverables do |deliverable|
        json.code deliverable.id
        json.title deliverable.title
        json.state deliverable.status
        json.due_on deliverable.due
        json.done_on deliverable.done_date
        json.weight deliverable.weight
        json.days_late deliverable.overdue_days
        json.files deliverable.file_count
      end
    end
  end
  json.outside_plan @listing.outside_plan do |task|
    json.code task.id
    json.title task.title
    json.status task.status
    json.due_on task.due
    json.parked task.parked
  end
  json.totals @listing.totals
  json.truncated @listing.cut?
  json.left_out @listing.left_out
  json.goals_left_out @listing.goals_left_out
end
json.summary t("planning.show.purpose", count: @listing.totals[:goals], **@listing.totals.slice(:goals, :projects, :deliverables))
json.warnings @listing.ways_to_the_rest.map { t("planning.show.left_out.#{it}") } if @listing.cut?

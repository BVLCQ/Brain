# Exports of a goal in a folder chosen for it alone (P6-04, C-09), each folder a test's own.
module GoalFolderFixtures
  include FakeDocs

  def his(name = "contadora") = chosen_folder.join(name).tap(&:mkpath)
  def goal = goals(:sem_sustos)
  def other_goal = goals(:produtores)

  def choose(path, goal: self.goal, as: :owner) = acting_as(as) { goal.reload.change_export_folder(path.to_s) }
  def write(goal: self.goal, as: :owner, **) = acting_as(as) { Export.write(kind: "goal", subject: goal.code, **) }
  def names(folder) = folder.children.select(&:file?).map { it.basename.to_s }.sort
  def texts(folder) = names(folder).to_h { [ it, folder.join(it).binread ] }

  def refresh = acting_as(:system) { Export::Refresh.run }
end

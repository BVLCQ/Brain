# What nobody waits for: a round of Auto-sync, the jobs of the schedule that only look, a copy, the search index, an export, and the
# import of a Brain 2 of as many tasks.
require Rails.root.join("test/support/brain2_folder")

system_now = ->(&act) { Current.set(presence: "system") { act.call } }
owner = ->(&act) { Current.set(presence: "owner", via: "ui") { act.call } }
place = Pathname(ENV.fetch("BRAIN_DATA_DIR")).dirname
once = { runs: 1, warmup: 0 }

[ AutoSync::TickJob, Backup::TickJob, Phone::WatchJob, Services::WatchJob, Export::FinishJob, Memory::UsageCatchUpJob, Harness::DriftCheckJob ].each do |job|
  READINGS.take("#{job.name}", runs: 3, warmup: 1) { job.perform_now; nil }
end

READINGS.take("a round of Auto-sync", runs: 2, warmup: 1, before: -> { owner.() { AutoSync.start_now } }) { it.execute_now; nil }
READINGS.take("Saúde looks at everything", runs: 2, warmup: 1) { Health::Report.run; nil }
READINGS.take("the search: what it does not find", runs: 3) { Search::Standing.new.out; nil }
READINGS.take("the search: the daily repair", **once) { Search.repair; nil }
READINGS.take("the search: every entry again", **once) { Search.rebuild; nil }

copies = place.join("home/copias").tap(&:mkpath).realpath
Backup::Folder.define_singleton_method(:current) { |*| new(copies) }
READINGS.take("a backup", **once, before: -> { owner.() { Backup.start_now } }) { it.execute_now; raise it.reload.steps.map(&:message).inspect unless it.reload.status == Run::STATUSES[:succeeded] }

project = Project.find(Task.where.not(project_id: nil).group(:project_id).order(Arel.sql("COUNT(*) DESC")).limit(1).pick(:project_id))
exports = place.join("home/exportados").tap(&:mkpath)
owner.() { project.goal.change_export_folder(exports.to_s) }
READINGS.take("export the goal with the longest list", **once) { owner.() { Export.write(kind: "goal", subject: project.goal.code) }; nil }
READINGS.take("the round's look at the exports", runs: 2, warmup: 0) { system_now.() { Export::Refresh.run }; nil }

tasks = Integer(place.join("data/brain-scale-benchmark").read)
folder = place.join("brain2")
lines = [ Brain2Folder.owner_added ]
number = 1
tasks.times do |index|
  code = format("TASK-%04d", index + 1)
  title = "#{DemoContent::Scale::VERBS[index % 10]} #{DemoContent::Scale.new(tasks).word(index)}"
  lines << Brain2Folder.event(number += 1, "action.opened", id: code, data: { "title" => title, "owner" => "voce" })
  lines << Brain2Folder.event(number += 1, "action.closed", id: code, data: { "how" => "feito" }) unless (index % 10).zero?
  lines << Brain2Folder.event(number += 1, "decision.made", id: format("DEC-%04d", (index / 4) + 1), data: { "title" => "Fica #{title}", "decided_by" => [ "voce" ] }) if (index % 4).zero?
end
Brain2Folder.write_brain2(folder, lines)
READINGS.take("import a Brain 2 of as many tasks (#{lines.size} lines)", **once) do
  check = Brain2Import::Check.new(folder.to_s, dir: place.join("tmp").to_s)
  check.run
  raise check.error unless check.ok?
end

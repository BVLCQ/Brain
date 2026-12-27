# How far a goal or a project has come and how it is doing: the computed progress, the declared one beside it, the health.
json.progress node.progress.pct
json.progress_label node.progress.label
if (declared = node.declared)
  json.declared_progress { json.pct declared[:pct]; json.note declared[:note]; json.declared_on declared[:date] }
else
  json.declared_progress nil
end
json.health { json.level node.health.level; json.reason node.health.reason; json.from node.health.from }

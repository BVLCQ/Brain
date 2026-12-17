json.code node.code
json.title node.title
json.status node.status
if node.is_a?(Goal)
  json.horizon_on node.horizon_on
  json.why node.why
else
  json.goal node.goal.code
  json.owner node.owner&.slug
end
json.progress node.progress.pct
json.progress_label node.progress.label
if (declared = node.declared_progress)
  json.declared_progress { json.pct declared.pct; json.note declared.note; json.declared_on declared.declared_on }
else
  json.declared_progress nil
end

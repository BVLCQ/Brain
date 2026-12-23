json.data do
  json.target @link.target_code
  json.kind @link.kind
  json.ref @link.ref
  json.title @link.title
  json.watch @link.watch
  # The link it took the place of, or null: what left the record's page by this act.
  json.replaced @link.replaced&.slice(:kind, :ref, :title, :watch)
end
json.summary summary

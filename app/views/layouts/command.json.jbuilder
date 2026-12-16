# The envelope of every successful command (F-02, spec/03 §2): `ok`, then what the action's own jbuilder wrote: `data`,
# `summary`, and `breadcrumbs` and `warnings` when it has them. A refusal is commands/error.
json.ok true
json.merge! JSON.parse(yield)

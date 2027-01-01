# The envelope of every successful command (F-02, spec/03 §2): `ok`, then what the action's own jbuilder wrote: `data`,
# `summary`, and `breadcrumbs` and `warnings` when it has them, the year taken for a day with none among them. A refusal is
# commands/error.
answer = JSON.parse(yield)

json.ok true
json.merge! answer
json.warnings [ *answer["warnings"], *years_taken ] if years_taken.any?

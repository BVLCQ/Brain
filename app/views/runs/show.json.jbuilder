json.data do
  json.partial! "runs/run", run: @run
end
json.summary @summary || t("runs.summaries.shown", title: @run.title, state: t(@run.state, scope: "runs.states"))

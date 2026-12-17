# Continuar (E-12): takes up a run that a crash or a restart interrupted, at the step it was on (Run#resume). A run
# another process still runs, or that is not running, is left alone.
class Runs::ResumptionsController < ApplicationController
  include RunScoped

  command "runs.resume", on: :create, kind: :owner_act, irreversible: true, scope: :run, ui: true,
    params: { prov: { type: :string, enum: RunScoped::PROVENANCES }, source: { type: :string, max: 200 } }, example: {}

  def create
    resumed = @run.resume(**provenance)
    respond_with_run t(resumed ? "runs.summaries.resumed" : "runs.summaries.not_resumed", title: @run.title)
  end
end

# Continuar (E-12): takes up a run that a crash or a restart interrupted, at the step it was on (Run#resume). A run
# another process still runs, or that is not running, is left alone, and says so; beside another job this one may not work
# with, it is refused in that kind's words (Run::Kind's `alone`).
class Runs::ResumptionsController < ApplicationController
  include RunScoped

  command "runs.resume", on: :create, kind: :owner_act, irreversible: true, scope: :run, ui: true,
    params: { prov: { type: :string, enum: RunScoped::PROVENANCES }, source: { type: :string, code: true, max: 200 } }, example: {}

  def create
    if @run.resume(**provenance)
      respond_with_run t("runs.summaries.resumed", title: @run.title)
    else
      respond_with_nothing_done "runs.summaries.not_resumed"
    end
  end
end

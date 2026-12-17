# Cancelar o job (E-12): stops a run before its next step (Run#cancel). A run that already ended is left alone.
class Runs::CancellationsController < ApplicationController
  include RunScoped

  command "runs.cancel", on: :create, kind: :owner_act, irreversible: true, scope: :run, ui: true,
    params: { prov: { type: :string, enum: RunScoped::PROVENANCES }, source: { type: :string, max: 200 } }, example: {}

  def create
    canceled = @run.cancel(**provenance)
    respond_with_run t(canceled ? "runs.summaries.canceled" : "runs.summaries.not_canceled", title: @run.title)
  end
end

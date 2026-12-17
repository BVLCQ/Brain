# Tentar de novo (E-12): runs a failed run's failed step again, and the rest after it. Who may is the class of the
# command that started the run (Run#retry, ADR-0003); a second press finds nothing left to retry and changes nothing.
class Runs::RetriesController < ApplicationController
  include RunScoped

  command "runs.retry", on: :create, kind: :owner_act, irreversible: true, scope: :run, ui: true,
    params: { prov: { type: :string, enum: RunScoped::PROVENANCES }, source: { type: :string, max: 200 } }, example: {}

  def create
    retried = @run.retry(**provenance)
    respond_with_run t(retried ? "runs.summaries.retried" : "runs.summaries.not_retried", title: @run.title)
  end
end

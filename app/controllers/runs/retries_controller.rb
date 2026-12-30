# Tentar de novo (E-12): runs a failed run's failed step again, and the rest after it. Who may is the class of the
# command that started the run (Run#retry, ADR-0003). A second press changes nothing and says the run is under way; beside
# another job this one may not work with, it is refused in that kind's words (Run::Kind's `alone`).
class Runs::RetriesController < ApplicationController
  include RunScoped

  command "runs.retry", on: :create, kind: :owner_act, irreversible: true, scope: :run, ui: true,
    params: { prov: { type: :string, enum: RunScoped::PROVENANCES }, source: { type: :string, code: true, max: 200 } }, example: {}

  def create
    if @run.retry(**provenance)
      respond_with_run t("runs.summaries.retried", title: @run.title)
    else
      respond_with_nothing_done "runs.summaries.not_retried"
    end
  end
end

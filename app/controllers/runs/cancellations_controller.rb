# Cancelar o trabalho (E-12): stops a run before its next step (Run#cancel). A run that already ended is left alone. It cannot
# be undone, so the owner confirms it in the `confirm` gate's dialog (P3-04); Tentar de novo and Continuar stay one key.
class Runs::CancellationsController < ApplicationController
  include RunScoped

  command "runs.cancel", on: :create, kind: :owner_act, gate: :confirm, irreversible: true, scope: :run, ui: true,
    params: { prov: { type: :string, enum: RunScoped::PROVENANCES }, source: { type: :string, code: true, max: 200 } }, example: {}

  def create
    canceled = @run.cancel(**provenance)
    respond_with_run t(canceled ? "runs.summaries.canceled" : "runs.summaries.not_canceled", title: @run.title)
  end

  private
    # What the gate's dialog shows: the job, and that cancelling it is for good.
    def gate_preview
      [ Gate::Line.say("runs.gate.cancel", title: @run.title) ]
    end
end

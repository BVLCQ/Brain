# Descartar (x; E-forms-map row 16; Brain 2's `action drop`): the task leaves the board and the counts, and says why. The
# `reason` gate asks the reason in its dialog, with no prefill (spec/04 §5), and the reason stays in the event. It is an
# owner act (Task::Droppable): the owner, or an agent relaying his words; an agent alone proposes it in Revisão. Its
# inverse is reopening.
class Tasks::DropsController < ApplicationController
  include TaskScoped

  command "actions.drop", on: :create, kind: :owner_act, gate: :reason, inverse: "actions.reopen", scope: :task, ui: true,
    params: { reason: { type: :string, max: 500 }, duplicate_of: { type: :string, max: 100, input: :none } }
      .merge(Brain::Commands::Declaration::PROVENANCE),
    example: { reason: "a reforma já resolve" }

  def create
    @task.drop(reason: params.dig(:task, :reason).to_s.strip, duplicate_of: params.dig(:task, :duplicate_of).presence, **provenance)

    respond_to do |format|
      format.html { redirect_to task_path(@task), status: :see_other, notice: t("tasks.acts.dropped", code: @task.code) }
      format.json do
        @summary = t("tasks.acts.dropped", code: @task.code)
        render "tasks/act", layout: "command"
      end
    end
  end

  private
    # What he drops, as what duplicate if one is named, and the open proposals it settles.
    def gate_plan
      other = Task.find_task(params.dig(:task, :duplicate_of)) if params.dig(:task, :duplicate_of).present?

      Gate::Plan.new(lines: [ Gate::Line.say("tasks.gates.drop", code: Gate::Line.id(@task.code), title: @task.title),
        (Gate::Line.say("tasks.gates.drop_duplicate", code: Gate::Line.id(other.code), title: other.title) if other), *@task.settled_by_dropping(duplicate_of: other).map(&:line) ].compact)
    end
end

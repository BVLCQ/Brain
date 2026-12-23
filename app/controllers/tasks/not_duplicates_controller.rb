# Manter as duas (G-08; Brain 2's `action not-dup`): this task and `other` were judged different, for a reason the
# `reason` gate asks in its dialog, and the pair leaves the duplicate scan. Anyone judges a pair, an agent with its
# provenance; Desfazer puts the pair back in the scan.
class Tasks::NotDuplicatesController < ApplicationController
  include ReviewWrites

  command "actions.not_dup", on: :create, kind: :fact, owner_word: :guarded, gate: :reason, inverse: "events.undo", ui: true,
    params: { other: { type: :string, required: true, max: 40 }, reason: { type: :string, max: 2_000 }, **Brain::Commands::Declaration::PROVENANCE },
    example: { other: "TASK-0904", reason: "uma é o cardápio de Natal, a outra o imposto do mês" }

  before_action :set_tasks

  def create
    @task.not_duplicate(@other, reason: params[:reason], **provenance)

    respond_with_review t("tasks.not_duplicates.create.kept", code: @task.code, other: @other.code), { code: @task.code, other: @other.code }
  end

  private
    def set_tasks
      @task = Task.find_by_code!(Codes.parse(params[:task_id]))
      @other = Task.find_by_code!(Codes.parse(params[:other]) || params[:other])
    end

    # The two titles he judges, and the open proposals about this task that judging settles.
    def gate_plan
      Gate::Plan.new(lines: [ Gate::Line.say("tasks.not_duplicates.create.preview", code: Gate::Line.id(@task.code), title: @task.title, other: Gate::Line.id(@other.code),
        other_title: @other.title),
        *@task.settled_by_touching.map(&:line) ])
    end
end

# Manter as duas (G-08; Brain 2's `action not-dup`): this task and `other` were judged different, and the pair leaves the
# duplicate scan, at one press. Nobody is asked why (Q-38): a reason that is given stays with the pair. Anyone judges a
# pair, an agent with its provenance; Desfazer puts the pair back in the scan.
class Tasks::NotDuplicatesController < ApplicationController
  include ReviewWrites

  command "actions.not_dup", on: :create, kind: :fact, owner_word: :guarded, inverse: "events.undo", ui: true,
    params: { other: { type: :string, code: true, required: true, max: 40 }, reason: { type: :string, max: 2_000 }, **Brain::Commands::Declaration::PROVENANCE },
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
end

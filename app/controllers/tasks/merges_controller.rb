# Unir, a duplicate pair's merge (G-08; Brain 2's `action merge`): this task is the duplicate, and `into` the one that
# stays, which takes what only this one had. The owner merges at once, through the `confirm` gate: Revisão's open pair
# shows what merging does and carries its ticket. An agent merges on the decider's yes, with the verdict on the events;
# on its no it is refused with the decider's reason, and with no decider, or one down, it opens an `unificar-acao`
# proposal for the owner instead (Task::Duplicable#merge_or_propose). Desfazer undoes the merge in one step.
class Tasks::MergesController < ApplicationController
  include ReviewWrites

  command "actions.merge", on: :create, kind: :owner_act, decided: true, owner_word: :guarded, gate: :confirm, inverse: "events.undo", ui: true,
    params: { into: { type: :string, required: true, max: 40 }, title: { type: :string, max: 300 }, reason: { type: :string, max: 2_000 },
      **Brain::Commands::Declaration::PROVENANCE },
    example: { into: "TASK-0902" }

  before_action :set_tasks

  def create
    result = @task.merge_or_propose(into: @into, title: params[:title].presence, reason: params[:reason].presence, judgement: @judgement, **provenance)

    if result.is_a?(Proposal)
      # The pair's open proposal may be an older one, the other way round or to drop one of the two: it is said as it is.
      respond_with_review t(@judgement.asked_nobody ? :none : :undecided, scope: "tasks.merges.create.proposed", proposal: result.code, effect: result.effect_line),
        { code: result.target.code, into: result.into.code, proposal: result.code }
    else
      respond_with_review t("tasks.merges.create.merged", code: @task.code, into: @into.code), { code: @task.code, into: @into.code, status: @task.reload.status }
    end
  end

  private
    # An agent's merge asks the decider first, before the transaction that holds the act (#125): what leaves the machine
    # stays listed whatever the answer, and nobody waits for SQLite's write lock while a provider thinks. The two tasks are
    # read again inside, and Task#merge_or_propose checks that they are still what was judged.
    def hold_gate(&)
      if Current.voice == "agent"
        set_tasks
        @judgement = @task.judge_duplicate(@into, title: params[:title].presence, **provenance)
      end

      super
    end

    def set_tasks
      @task = Task.find_by_code!(Codes.parse(params[:task_id]))
      @into = Task.find_by_code!(Codes.parse(params[:into]) || params[:into])
    end

    # Desfazer takes the merge back from the task that stays (Task#unmerge), which reopens the duplicate itself: the
    # duplicate's drop is part of the merge, and undoing it on its own first would leave nothing to unmerge.
    def undo_event_ids
      super - Event.where(id: super, action: "task_dropped").ids
    end

    # What the merge writes: shown, bound and written as one (Task::Merge).
    def gate_plan
      @task.merge_plan(into: @into, title: params[:title], reason: params[:reason])
    end
end

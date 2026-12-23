# The task an action acts on, from the path (`/tarefas/:task_id/…`), after the command layer judged the caller (P3-07). It
# answers both faces of a one-control write the same way: the owner's page goes back where he acted, with a toast that
# says what happened (and Desfazer, E-11), or with the model's reason in the owner's words when the model refused, never
# an error page or an event's name (L-07, pitfall 9); an agent gets the task and the summary, or F-06's refusal.
module TaskScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_task
    rescue_from Brain::Error, ActiveRecord::RecordInvalid, with: :refuse_on_page
  end

  private
    def set_task
      @task = Task.find_by_code!(params[:task_id])
    end

    # What an agent says about where a fact came from: the owner's own pages never say it (a browser cannot assert it).
    def provenance
      Current.presence == "owner" ? {} : params.fetch(:task, {}).permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end

    def respond_with_task(summary)
      respond_to do |format|
        format.html { redirect_back_or_to task_path(@task), status: :see_other, notice: summary }
        format.json do
          @summary = summary
          render "tasks/act", layout: "command"
        end
      end
    end

    def refuse_on_page(error)
      if error.is_a?(ActiveRecord::RecordInvalid)
        error = Brain::Error::Validation.new(error.record.errors.full_messages.to_sentence, field: error.record.errors.attribute_names.first.to_s)
      end

      if request.format.json?
        render_error error
      else
        redirect_back_or_to task_path(@task || params[:task_id]), status: :see_other, alert: Form::Definition.owner_words(error.message)
      end
    end
end

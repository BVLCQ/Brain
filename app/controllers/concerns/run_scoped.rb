# The run an action acts on, from the path (`/execucoes/:run_id/…`), after the command layer judged the caller.
module RunScoped
  extend ActiveSupport::Concern

  # The provenance an agent states for what it does (Eventable); the owner's is his own, declared in the panel.
  PROVENANCES = %w[ doc observado declarado sem-fonte ].freeze

  included do
    before_action :set_run
    # Another job at work that this one may not work beside (Run::Kind's `alone`): said where he pressed.
    rescue_from Brain::Error::Validation, with: :refuse_on_page
  end

  private
    def set_run
      @run = Run.includes(:steps).find(params[:run_id])
    end

    def provenance
      params.fetch(:run, {}).permit(:prov, :source).to_h.symbolize_keys
    end

    # A press that changed nothing says what it found, in a toast on the page: the run already on its way (a double press), or
    # `otherwise`, that there is nothing to take up.
    def respond_with_nothing_done(otherwise)
      summary = t(@run.active? && !@run.interrupted? ? "runs.summaries.under_way" : otherwise, title: @run.title)
      respond_with_run summary, notice: summary
    end

    # Back to the page the card is on, for the owner (the run's own, or one that embeds its card, Agentes' detail), where the
    # card shows what the act did; its JSON face, with what the act did, for an agent.
    def respond_with_run(summary, notice: nil)
      respond_to do |format|
        format.html { redirect_back_or_to run_path(@run), notice: }
        format.json do
          @summary = summary
          render "runs/show", layout: "command"
        end
      end
    end

    def refuse_on_page(error)
      request.format.json? ? render_error(error) : redirect_back_or_to(run_path(@run), alert: error.message)
    end
end

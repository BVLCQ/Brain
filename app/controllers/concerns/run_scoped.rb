# The run an action acts on, from the path (`/execucoes/:run_id/…`), after the command layer judged the caller.
module RunScoped
  extend ActiveSupport::Concern

  # The provenance an agent states for what it does (Eventable); the owner's is his own, declared in the panel.
  PROVENANCES = %w[ doc observado declarado sem-fonte ].freeze

  included do
    before_action :set_run
  end

  private
    def set_run
      @run = Run.includes(:steps).find(params[:run_id])
    end

    def provenance
      params.fetch(:run, {}).permit(:prov, :source).to_h.symbolize_keys
    end

    # Back to the page the card is on, for the owner (the run's own, or one that embeds its card, Agentes' detail); its
    # JSON face, with what the act did, for an agent.
    def respond_with_run(summary)
      respond_to do |format|
        format.html { redirect_back_or_to run_path(@run) }
        format.json do
          @summary = summary
          render "runs/show", layout: "command"
        end
      end
    end
end

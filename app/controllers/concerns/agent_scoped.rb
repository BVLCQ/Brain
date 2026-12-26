# The agent an action of Agentes acts on, from the path (`/configuracoes/agentes/:agent/…`, one of Harness::Agent's), and
# how its answer reaches the owner: back on the agent's detail, or on Seu agente when the setup's form named that step
# (`return_to`), with what happened or why nothing was written, in his words (`harnesses.refusals`), never the file it is
# about (L-07). None of these actions is a command: each is the owner's in his own session (Harness::Connectable), so they
# answer the page alone.
module AgentScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_harness
    rescue_from Harness::Refused, with: :refused
    rescue_from Brain::Error::Validation, with: :refused
  end

  private
    def set_harness
      @harness = Harness.of(params[:agent])
    end

    def back_to_agent(notice: nil, alert: nil)
      step = Setup::Step.address(params[:return_to])
      redirect_to step ? "#{step}?#{{ agente: @harness.agent_kind }.to_query}" : settings_agents_path(agente: @harness.agent_kind), status: :see_other, notice:, alert:
    end

    def refused(error)
      message = error.is_a?(Harness::Refused) ? Harness::Kinds.message_for(error) : error.message
      back_to_agent alert: message
    end
end

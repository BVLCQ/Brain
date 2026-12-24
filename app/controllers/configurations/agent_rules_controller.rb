# A permission he gave an agent with "liberar sempre", taken back on Agentes (#138): the safe side, so anyone present or not
# may, and there is no way back but his yes to the agent's next question (Harness::Permissible).
class Configurations::AgentRulesController < Configurations::BaseController
  include RefusedOnPage

  command "settings.rule_withdraw", on: :destroy, kind: :fact, irreversible: true, ui: true,
    owner_word: "withdraws a permission anyone may withdraw, the safe side (#138): the way back is only his yes to the agent's next ask",
    params: { rule: { type: :string, required: true, max: Harness::AllowRule::MAX_LENGTH }, **Brain::Commands::Declaration::PROVENANCE },
    example: { rule: "Bash(git:*)" }

  def destroy
    harness = Harness.of(params[:agent])
    withdrawn = harness.withdraw_rule(params[:rule], **provenance)
    summary = t(withdrawn ? "done" : "not_held", scope: "configurations.agent_rules.destroy", agent: harness.name)

    respond_to do |format|
      format.html { redirect_to settings_agents_path(agente: harness.agent_kind), status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { agent: harness.slug, withdrawn:, rules: harness.allow_rules }, summary: } }
    end
  end

  private
    # The owner's page never states a provenance (a browser cannot assert it); an agent's comes with its call.
    def provenance
      Current.presence == "owner" ? {} : params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end
end

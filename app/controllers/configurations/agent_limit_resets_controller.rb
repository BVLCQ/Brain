# Voltar, on one switch that he changed, and "Voltar ao começo", on all of them (P4-16b): each goes back to how it starts, in one act with one
# Desfazer. The form of all says which the page showed as changed, so one that he changed elsewhere since stays as he left it.
class Configurations::AgentLimitResetsController < Configurations::BaseController
  include RefusedOnPage

  def create
    params[:switch] ? reset_one : reset_shown
    redirect_to settings_agent_limits_path, status: :see_other
  end

  private
    def reset_one
      switch = Autonomy::Limits.find(params[:switch]) or raise ActiveRecord::RecordNotFound
      Preference.current.reset_agent_limits([ switch.key ], name: switch.name)
      flash[:notice] = switch.starts_on? ? t("configurations.agent_limit_resets.create.one_on", name: switch.name) : t("configurations.agent_limit_resets.create.one_off", name: switch.name)
    end

    def reset_shown
      known = Autonomy::Limits.all.map(&:key) | Preference.current.agent_limits.keys
      shown = (known & Array(params[:shown])).presence or raise ActiveRecord::RecordNotFound
      Preference.current.reset_agent_limits(shown, name: t("agent_limits.all"))
      left = Configurations::AgentLimits.new.then { it.changed.size + it.absent.size }
      flash[:notice] = left.zero? ? t("configurations.agent_limit_resets.create.all") : t("configurations.agent_limit_resets.create.all_but", count: left)
    end
end

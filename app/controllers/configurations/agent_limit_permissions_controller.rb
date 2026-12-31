# Permitir, beside what a switch that was off refused (P4-16b): turns that switch on, with its Desfazer. What was refused is not done by it, and
# the answer says so: the agent has to be asked again.
class Configurations::AgentLimitPermissionsController < Configurations::BaseController
  include RefusedOnPage

  def create
    switch = Autonomy::Limits.find(params[:switch]) or raise ActiveRecord::RecordNotFound
    Preference.current.change_agent_limits({ switch.key => true }, name: switch.name)
    redirect_to settings_agent_limits_path, status: :see_other, notice: t("configurations.agent_limit_permissions.create.permitted", name: switch.name)
  end
end

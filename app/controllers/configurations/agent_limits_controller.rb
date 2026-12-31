# Limites dos agentes (D-14, P-24): what an agent may bring in the owner's name. His alone, in his session at the computer, so nothing here
# is a command. The form says which way, and which switches it showed, so a page that got old turns nothing the other way, nor one he never saw.
class Configurations::AgentLimitsController < Configurations::BaseController
  include RefusedOnPage

  def show
    @limits = Configurations::AgentLimits.new
  end

  def update
    switches, name = pressed
    on = { "true" => true, "false" => false }.fetch(params[:on]) { raise ActiveRecord::RecordNotFound }
    Preference.current.change_agent_limits(switches.to_h { [ it.key, on ] }, name:)
    redirect_to settings_agent_limits_path, status: :see_other,
      notice: on ? t("configurations.agent_limits.update.turned_on", count: switches.size, name:) : t("configurations.agent_limits.update.turned_off", count: switches.size, name:)
  end

  private
    # One switch, or those of a subject that the page showed, and its name.
    def pressed
      if params[:subject]
        subject = Configurations::AgentLimits.new.subjects.find { it.key.to_s == params[:subject] } or raise ActiveRecord::RecordNotFound
        shown = subject.switches.select { it.key.in?(Array(params[:shown])) }.presence or raise ActiveRecord::RecordNotFound
        [ shown, subject.title ]
      else
        switch = Autonomy::Limits.find(params[:switch]) or raise ActiveRecord::RecordNotFound
        [ [ switch ], switch.name ]
      end
    end
end

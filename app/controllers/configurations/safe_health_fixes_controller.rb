# "Corrigir tudo o que é seguro" (spec/08 §6): the fixes marked safe of the checks that ask for one, and never another.
class Configurations::SafeHealthFixesController < Configurations::BaseController
  def create
    report, fixed = Health::Report.current.fix_safe

    if fixed.any?
      redirect_to settings_health_path, notice: t("configurations.health.notices.safe_fixed", count: fixed.size, checks: fixed.map { report[it].title }.to_sentence)
    else
      redirect_to settings_health_path, notice: t("configurations.health.notices.safe_none")
    end
  rescue Brain::Error => error
    redirect_to settings_health_path, alert: error.message
  end
end

# "Corrigir tudo o que é seguro" (spec/08 §6): the fixes marked safe of the checks that ask for one, and never another.
class Configurations::SafeHealthFixesController < Configurations::BaseController
  def create
    report, fixed, refused = Health::Report.current.fix_safe
    said = { safe_fixed: fixed, safe_refused: refused }.filter_map do |words, checks|
      t("configurations.health.notices.#{words}", count: checks.size, checks: checks.map { report[it].title }.to_sentence) if checks.any?
    end

    redirect_to settings_health_path, (refused.any? ? :alert : :notice) => said.join(" ").presence || t("configurations.health.notices.safe_none")
  rescue Brain::Error => error
    redirect_to settings_health_path, alert: error.message
  end
end

# One check's fix, the button on its card (B-07). The owner's act (Health::Fix): its event lands in Atividade, with its
# undo when it has one.
class Configurations::HealthFixesController < Configurations::BaseController
  def create
    report, event = Health::Report.current.fix(params[:finding_check])
    finding = report[params[:finding_check]]

    redirect_to settings_health_path, notice: event ? t("configurations.health.notices.fixed", check: finding.title) : t("configurations.health.notices.unchanged", check: finding.title)
  rescue Brain::Error => error
    redirect_to settings_health_path, alert: error.message
  end
end

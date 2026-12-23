# One check's fix, the button on its card (B-07). The owner's act (Health::Fix): its event lands in Atividade, with its
# undo when it has one.
class Configurations::HealthFixesController < Configurations::BaseController
  def create
    report, event = Health::Report.current.fix(params[:finding_check])
    finding = report[params[:finding_check]]

    outcome = if event.nil? then "unchanged" elsif event.particulars.keys.intersect?(%w[ refused unread ]) then "partly" else "fixed" end

    redirect_to settings_health_path, notice: t("configurations.health.notices.#{outcome}", check: finding.title)
  rescue Brain::Error => error
    redirect_to settings_health_path, alert: error.message
  end
end

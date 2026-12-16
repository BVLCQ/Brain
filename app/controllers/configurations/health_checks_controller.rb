# "Checar de novo": every check runs again now, and Saúde shows the new run.
class Configurations::HealthChecksController < Configurations::BaseController
  def create
    Health::Report.run
    redirect_to settings_health_path, notice: t("configurations.health.notices.checked")
  end
end

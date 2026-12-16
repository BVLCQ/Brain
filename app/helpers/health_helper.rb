# Saúde's words (spec/08 §6): when a check last ran, and the Configurações section that fixes one with no fix of its own.
module HealthHelper
  def health_checked_at(time)
    at = time.in_time_zone(Current.zone)
    minutes = ((Time.current - time) / 60).floor

    if minutes < 1
      t("health.checked.now")
    elsif minutes < 60
      t("health.checked.minutes", count: minutes)
    elsif at.to_date == Current.today
      t("health.checked.today", time: at.strftime("%H:%M"))
    else
      at.strftime("%d/%m %H:%M")
    end
  end

  def health_link(finding)
    Nav::SETTINGS.find { it.key == finding.link } if finding.link
  end
end

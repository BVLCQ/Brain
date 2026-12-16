# Conquistas' words (K-03; the owner's pick D of `conquistas`): the week the pager shows, as the owner says it.
module WinsHelper
  # "Esta semana · 14/12 a 20/12", "Semana passada · 07/12 a 13/12", "Semana de 30/11 a 06/12".
  def wins_week_label(week)
    days = t("wins.index.days", from: week.monday.strftime("%d/%m"), to: week.monday.end_of_week.strftime("%d/%m"))

    if week.current?
      t("wins.index.this_week", days:)
    elsif week.last_week?
      t("wins.index.last_week", days:)
    else
      t("wins.index.week_of", days:)
    end
  end
end

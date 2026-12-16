# Linha do tempo's words (K-03; the owner's pick D of `linha`): a day as the owner reads it, each filter option's name,
# and the address a set of filters makes.
module TimelinesHelper
  # "Hoje · seg 14/12", "Ontem · dom 13/12", "sáb 12/12".
  def timeline_day(date)
    case (Current.today - date).to_i
    when 0 then t("timelines.show.today", day: day_label(date))
    when 1 then t("timelines.show.yesterday", day: day_label(date))
    else day_label(date)
    end
  end

  def timeline_option_label(key, option)
    if option.value.nil?
      t(key, scope: "timelines.show.all")
    elsif key == :kind
      t(option.value, scope: "timelines.show.kinds")
    elsif key == :project
      [ option.value, option.label ].compact_blank.join(" · ")
    else
      option.label
    end
  end

  # The filters in the address's own words (tipo, projeto, pessoa).
  def timeline_params(filters)
    filters.transform_keys { TimelinesController::PARAMS.fetch(it) }
  end
end

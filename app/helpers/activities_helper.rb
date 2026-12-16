# The activity drawer's words (E-10): when, who and what, from the event's own fields. Every value is data and goes
# through Rails' escaping (M-06). P3-15 gives each command family its own line; until then the line is who, the verb
# and the record.
module ActivitiesHelper
  def activity_time(event)
    at = event.created_at.in_time_zone(Current.zone)

    if at.to_date == Current.today
      at.strftime("%H:%M")
    elsif at.to_date == Current.today - 1
      t("activities.time.yesterday", time: at.strftime("%H:%M"))
    else
      at.strftime("%d/%m %H:%M")
    end
  end

  def activity_line(event)
    t("activities.line", who: activity_who(event), verb: activity_verb(event), record: activity_record(event)).strip.upcase_first
  end

  def activity_fields(event)
    { action: event.action, presence: event.presence, prov: event.prov, source: event.source, quote: event.quote,
      particulars: (event.particulars.to_json if event.particulars.present?) }
      .compact_blank.transform_keys { t(it, scope: "activities.fields") }
  end

  private
    def activity_who(event)
      t(event.actor_kind, scope: "activities.who", name: event.actor_name.presence || t("activities.who.unnamed"))
    end

    # The longest verb the action ends with: task_progress_declared is declared progress, not a declaration.
    def activity_verb(event)
      verbs = t("activities.verbs")
      verb = verbs.keys.map(&:to_s).select { event.action.to_s.end_with?("_#{it}") }.max_by(&:size)

      verb ? verbs[verb.to_sym] : t("activities.verb_other")
    end

    def activity_record(event)
      event.code.presence ||
        t(event.eventable_type.to_s.demodulize.underscore.presence || "other", scope: "activities.records", default: t("activities.records.other"))
    end
end

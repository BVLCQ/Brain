# Pessoas' words (K-03): when someone was last met, a task's due date as the owner reads it, and where things stand with
# a person, in one sentence built from the records, never from the agent's prose.
module PeopleHelper
  def people_last_interaction(person)
    if (last = person.last_interaction)
      relative_day(last[:date])
    else
      t("people.last_unknown")
    end
  end

  # Late in red, a suggested date in its own colour (U15), otherwise the day, or no due at all.
  def people_task_due(task)
    if task.days_late.positive?
      tag.span t("people.due.late", count: task.days_late), class: "text-xs text-error"
    elsif task.due_on
      tag.span day_label(task.due_on), class: class_names("text-xs", task.due_suggested ? "text-sug-date" : "text-muted")
    else
      tag.span t("people.due.none"), class: "text-xs text-muted"
    end
  end

  # "Te deve 1 (TASK-0903, vence qua 16/12). Você não deve nada. 1 decisão juntos, a última em 10/12. Última conversa
  # registrada: Reunião da obra, há 4 dias."
  def people_where_we_are(person, owes_me, i_owe, decisions)
    parts = []
    parts << (owes_me.any? ? t("people.where.owes_me", count: owes_me.size, items: owes_me.map { people_owed_item(it) }.join("; ")) : t("people.where.owes_nothing"))
    parts << (i_owe.any? ? t("people.where.i_owe", count: i_owe.size) : t("people.where.i_owe_nothing"))
    parts << t("people.where.decisions", count: decisions.size, date: decisions.first.date.strftime("%d/%m")) if decisions.any?
    parts << t("people.where.last", title: person.last_interaction[:title], when: relative_day(person.last_interaction[:date])) if person.last_interaction
    parts.join(" ")
  end

  private
    def people_owed_item(task)
      due = if task.days_late.positive?
        t("people.due.late", count: task.days_late)
      elsif task.due_on
        t("people.due.on", day: day_label(task.due_on))
      else
        t("people.due.none")
      end

      "#{task.id}, #{due}"
    end
end

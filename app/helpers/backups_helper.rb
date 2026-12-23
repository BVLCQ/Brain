# Backup's words (spec/06 §6): when a copy was made, as the calendar says it, and its size.
module BackupsHelper
  def backup_age(moment)
    return t("backups.ahead") if moment > Current.time + Backup::AHEAD

    days = (Current.today - moment.in_time_zone(Current.zone).to_date).to_i.clamp(0..)
    t("backups.age", count: days)
  end

  def backup_size(bytes)
    bytes ? number_to_human_size(bytes) : "–"
  end

  def backup_weekday(weekday)
    t("configurations.backup.show.weekdays")[weekday - 1]
  end

  # Why the weekly copy does not run, over the way to Portas.
  def backup_weekly_note(standing)
    if standing.consent_unregistered? then t("backups.consent.unregistered")
    elsif standing.awaiting_consent? then t("backups.consent.waiting")
    else t("configurations.backup.show.weekly_off")
    end
  end

  # How many there are of how many he asked for, and how many more stay for a document.
  def backup_copies_title(standing, keep)
    extra = standing.spared.size
    scope = "configurations.backup.show"
    extra.zero? ? t("#{scope}.copies", count: standing.kept, keep:) : t("#{scope}.copies_spared", count: extra, kept: standing.kept - extra, keep:)
  end

  # Why an old copy stays: the documents it stays for, the first by name.
  def backup_spared_note(spared)
    names = spared.names.map { "“#{it}”" }
    names << t("configurations.backup.show.spared_more", count: spared.count - names.size) if spared.count > names.size
    t(spared.read ? "spared_read" : "spared_unread", scope: "configurations.backup.show", count: spared.count, names: names.to_sentence)
  end

  BACKUP_STATES = { "ok" => "badge-success", "incomplete" => "badge-warning", "cloud" => "badge-ghost", "broken" => "badge-warning", "other" => "badge-ghost" }.freeze

  # What a line of the copies says of one: checked; with a file missing in it; in the cloud; unreadable; another computer's.
  def backup_copy_state(copy)
    if !copy.ok? then copy.state
    elsif !copy.own? then "other"
    elsif copy.incomplete.positive? then "incomplete"
    else "ok"
    end
  end

  def backup_copy_badge(copy)
    state = backup_copy_state(copy)
    tag.span t(state, scope: "backups.states"), class: "badge badge-sm badge-soft whitespace-nowrap #{BACKUP_STATES.fetch(state)}", data: { backup_state: state }
  end
end

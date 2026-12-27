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

  # How many there are of how many he asked for, and how many more stay.
  def backup_copies_title(standing, keep)
    beyond, spared = standing.beyond, standing.spared.values.count { !it.for_packages_alone? }
    return t("configurations.backup.show.copies", count: standing.kept, keep:) if beyond.zero?

    t(beyond == spared ? "copies_spared" : "copies_beyond", scope: "configurations.backup.show", count: beyond, kept: standing.kept - beyond, keep:)
  end

  # Why an old copy stayed: the documents it stays for, the first by name, those it only has the last version of, and the packages.
  def backup_spared_note(spared)
    documents, versions, packages = spared.documents, spared.versions, spared.packages
    package_words = backup_spared_words(spared.read ? "spared_package" : "spared_package_unread", packages.size, packages.first(Backup::NAMED)) if packages.any?
    return backup_spared_words("spared_last", spared.last_call.size, spared.last_call) if spared.last_call.any?
    return package_words if spared.for_packages_alone?
    return [ backup_spared_words("spared_unread", documents.count + versions.count, (versions.names + documents.names).uniq), package_words ].compact.join(" ") unless spared.read

    [ (backup_spared_words("spared_read", documents.count, documents.names) if documents.count.positive?),
      (backup_spared_words(documents.count.positive? ? "spared_version_too" : "spared_version", versions.count, versions.names) if versions.count.positive?), package_words ].compact.join(" ")
  end

  def backup_spared_words(key, count, names)
    t(key, scope: "configurations.backup.show", count:, names: Backup.in_words(names, count), most: Backup::Pruning::MOST_FOR_PACKAGES)
  end

  # What the page's poll compares: a step moved on, or the wait for a file of his began or ended.
  def restore_signature(restore)
    [ update_signature(restore.state), ("moving" if restore.waiting_for_a_move?), ("telling" if restore.being_told?) ].compact.join("-")
  end

  # Where he turns on again what stayed closed after a restore (Backup::Restore::Closing's keys).
  def restore_opening_path(key)
    kind, name = key.split(":", 2)
    case kind
    when "door" then settings_doors_path(porta: name)
    when "approval" then settings_doors_path
    when "auto_sync" then settings_routine_path
    when "developer_mode" then settings_developer_mode_path
    when "source" then settings_sources_path
    when "agent", "rule" then settings_agents_path
    when "repository" then settings_repositories_path
    else settings_extensions_path
    end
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

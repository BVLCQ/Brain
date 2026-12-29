# Configurações' words and marks: a level as a status dot with its name for screen readers, and a secret as
# "definida" or "ausente", never its value (M-05).
module SettingsHelper
  LEVEL_STATUSES = { "erro" => "status-error", "aviso" => "status-warning", "falta" => "status-warning", "info" => "status-info",
    "ok" => "status-success", "desligado" => "status-neutral" }.freeze

  def settings_level_dot(level)
    safe_join [ tag.span(class: "status #{LEVEL_STATUSES.fetch(level)} shrink-0", aria: { hidden: true }),
      tag.span(t(level, scope: "settings.levels"), class: "sr-only") ]
  end

  def settings_level_badge(level)
    badge = { "erro" => "badge-error", "aviso" => "badge-warning", "falta" => "badge-warning", "info" => "badge-info",
      "ok" => "badge-success" }.fetch(level, "badge-ghost")

    tag.span t(level, scope: "settings.levels"), class: "badge badge-sm badge-soft #{badge}"
  end

  # Whether a secret is set, in the only two words a screen may say about it.
  def settings_secret(set)
    state = set ? "set" : "missing"
    tag.span t(state, scope: "settings.secrets"), class: class_names("badge badge-sm badge-soft", "badge-success": set, "badge-warning": !set),
      data: { secret: state }
  end

  # A memory provider's name in a part's line: the words of one of this computer are the part's own, as the decider's local
  # runs on another program than the vectors'.
  def memory_provider_label(slot, name, default: name)
    t("configurations.memory.slots.providers_of.#{slot}.#{name}",
      default: [ :"configurations.memory.slots.providers.#{name}", default ])
  end

  # A tab that is a link to its own page: the active one is marked for screen readers too, and the others take the
  # muted colour, as daisyUI's faded tab text reads under AA (E-19).
  def settings_tab_link(label, path, active:, classes: nil, data: nil)
    link_to label, path, class: class_names("tab", classes, "tab-active": active, "text-muted": !active),
      aria: { current: ("page" if active) }, data:
  end

  def settings_time(time)
    if time
      time.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")
    else
      t("settings.never")
    end
  end

  # What a row of the egress register was for, in the owner's words (Privacidade). A door run whose door has no words of
  # its own here says the name its extension gives it, or that the extension is gone: never the register's own key.
  def settings_egress_purpose(entry)
    words = t("configurations.privacy.show.purposes.#{entry.purpose}", default: "")

    if words.present?
      words
    elsif entry.door_run? && DoorSetting.declared.key?(entry.door)
      t("configurations.privacy.show.purposes.door_named", door: DoorSetting.new(door: entry.door).title)
    elsif entry.door_run?
      t("configurations.privacy.show.purposes.door_gone")
    elsif Outbound::EXTENSION_PURPOSE.match?(entry.purpose)
      t("configurations.privacy.show.purposes.extension_own", extension: Extension::Natives.title_of(entry.purpose.delete_prefix("extension.")))
    else
      t("configurations.privacy.show.purposes.gone")
    end
  end

  # Where a yes of his is taken back (Configurations::Privacy): the one page that edits it.
  def privacy_consent_path(consent)
    kind, name = consent.page

    case kind
    when :memory then settings_memory_path
    when :extensions then settings_extensions_path
    when :network then settings_extension_network_path(name)
    when :door then DoorSetting.page(name)&.path || settings_doors_path(porta: name)
    else settings_doors_path(porta: name)
    end
  end

  # When the next Auto-sync round starts, in words (Rotina): today, tomorrow or the weekday, the time, and whether it is
  # the default (before the first shift); a round due now is a catch-up of a missed time. With none coming, why.
  def settings_next_auto_sync(next_round, enabled:)
    if next_round.nil?
      t("configurations.routines.auto_sync.next_round.#{enabled ? "none" : "off"}")
    else
      date = next_round.at.to_date
      t("configurations.routines.auto_sync.next_round.#{day_of(next_round)}", time: next_round.time,
        weekday: t("configurations.routines.show.weekdays")[date.cwday - 1], suffix: (t("configurations.routines.auto_sync.next_round.suffix") if next_round.default))
    end
  end

  private
    def day_of(next_round)
      return "now" if next_round.catch_up
      return "today" if next_round.at.to_date == Current.today
      return "tomorrow" if next_round.at.to_date == Current.today + 1

      "weekday"
    end
end

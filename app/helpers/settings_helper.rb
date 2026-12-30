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

  # What the pages of the mental models cost to write once, for as many as the records have subjects today (Memory::ReadingCost).
  def memory_pages_cost(setup)
    count = Memory::MentalModels.new(setup:).catalog.size
    cost = Memory::ReadingCost.new(setup:).of_pages(count)

    if cost.nil? then t("configurations.memory.mental_models.cost_unknown")
    elsif cost.zero? && count.positive? then t("configurations.memory.mental_models.cost_here")
    else
      least = cost < 0.01 ? t("configurations.memory.mental_models.cost_least") : "US$ #{number_with_precision(cost, precision: 2, separator: ",", delimiter: ".")}"
      t("configurations.memory.mental_models.cost", count:, cost: least)
    end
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

  DOOR_RUN_BADGES = { "under_way" => "badge-info", "unanswered" => "badge-warning", "looked" => "badge-ghost", "unseen" => "badge-warning", "part" => "badge-ghost", "done" => "badge-success",
    "warned" => "badge-warning", "unconfirmed" => "badge-warning", "unchecked" => "badge-ghost", "unknown" => "badge-warning", "failed" => "badge-error" }.freeze

  # A door of an extension that is off, or gone, or one that is no more. Nobody here names one of an extension that is gone, so its own name goes beside
  # the words, as somebody else's.
  def door_past_name(door) = door.extension || DoorSetting.retired?(door.door) ? door.title.upcase_first : safe_join([ door.title.upcase_first, theirs(door.door) ], " ")

  def door_run_badge(line) = tag.span(t(line.state, scope: "configurations.doors.register.states"), class: class_names("badge badge-sm badge-soft", DOOR_RUN_BADGES.fetch(line.state)))

  # A run of a door (Doors::Register::Line) in words: what it took, and of which record when one tells.
  def door_run_what(line)
    what = t(line.kind, scope: "configurations.connections.show.register_kind", default: t("configurations.doors.register.gone_kind")).upcase_first
    line.code ? t("configurations.doors.register.what_of", what:, code: line.code) : what
  end

  # What is known of the run itself, before how its act ended (Doors::Register::Acts): of a turn that wrote, what its agent said of it, and no more.
  def door_run_told(line)
    say = ->(key) { t(key, scope: "configurations.doors.register") }
    why = line.attempt.message.presence || say.("no_reason") if line.attempt&.falhou?

    if line.in_turns? && !line.look? && line.state != "under_way"
      claim = line.attempt ? why || say.("claimed") : say.("silent")
      line.ending&.words ? (claim if line.ending.at.nil?) : "#{claim} #{say.("ended.#{line.state}")}"
    else
      [ say.("ended.#{line.state}"), (why unless line.ending&.words) ].compact.join(" ")
    end
  end

  # When, who asked, which agent took it, under whose yes, and the digest of what he approved.
  def door_run_facts(line)
    say = ->(key, **values) { t(key, scope: "configurations.doors.register", **values) }
    who = line.presence == "agent" && line.asked_by.nil? ? "agent_unknown" : line.presence

    [ settings_time(line.created_at), say.("who.#{who.in?(Current::PRESENCES) || who == "agent_unknown" ? who : "unknown"}", name: (Gate::Line.id(line.asked_by) if line.asked_by)),
      line.harness ? say.("by", name: line.harness.name) : say.("by_unknown"),
      say.("yes.#{line.yes}", at: settings_time(line.approval&.created_at)), say.("digest", digest: "#{line.payload_digest.first(12)}…") ].compact.join(" · ")
  end

  # The page where a run is undone: the extension's, or the export's own.
  def door_run_path(line) = line.page || (export_path(line.code) if line.code)

  # Where a yes of his is taken back (Configurations::Privacy): the one page that edits it.
  def privacy_consent_path(consent)
    kind, name = consent.page

    case kind
    when :memory then settings_memory_path
    when :extensions then settings_extensions_path
    when :network then settings_extension_network_path(name)
    when :phones then settings_phones_path(anchor: "device_#{name}")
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

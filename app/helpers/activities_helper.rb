# The activity drawer's words (E-10): when, who and what, from the event's own fields. Every value is data and goes
# through Rails' escaping (M-06): the lines are plain strings, never html_safe, whatever the particulars hold.
module ActivitiesHelper
  # The longest a particular reads in a line: a line is one line, whatever an agent wrote in the event.
  LINE_VALUE_MAX = 80
  # An approved act's name, so that the code after it still fits in the value.
  ACT_MAX = 60

  # The drawer's filter by who acted (the owner's pick D of `atividade`): everyone (""), then the owner, an agent, an
  # Auto-sync run, an extension and the system.
  ACTOR_FILTERS = [ "", *%w[ owner agent autosync extension system ] ].freeze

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

  # An undo reads as what it took back (E-11), so the history says both: "Você fechou TASK-0012", then "Você desfez:
  # fechou TASK-0012". An approval's reads as its own line, "retirou a aprovação de …": the act it approved was not undone.
  def activity_line(event)
    if reads_as_undo?(event)
      t("activities.line_undo", who: activity_who(event, in_a_line: true), what: activity_what(event.undoes_event))
    else
      t("activities.line", who: activity_who(event, in_a_line: true), what: activity_what(event))
    end.strip.upcase_first
  end

  # A record's code is one unit: the line's codes (`TASK-0146`, `PROJ-3.2`) stand in a no-wrap span, so a narrow row
  # wraps around them, never through their hyphen (P4-09b). The words around them stay escaped text.
  def activity_line_with_codes(line)
    code = /(#{Codes.pattern("TASK")}|#{Codes.pattern("PROJ", deliverable: true)})/
    safe_join(line.split(code).each_with_index.map do |part, i|
      i.odd? ? tag.span(part, class: "whitespace-nowrap") : part
    end)
  end

  # The drawer's columns (the owner's pick D of `atividade''): who acted, "Você", "Agente claude-code", and what was done,
  # "Fechou TASK-0012"; an undo reads as what it took back, "Desfez: fechou TASK-0012".
  def activity_actor(event)
    activity_who(event).upcase_first
  end

  def activity_summary(event)
    if reads_as_undo?(event)
      t("activities.summary_undo", what: activity_what(event.undoes_event))
    else
      activity_what(event)
    end.strip.upcase_first
  end

  # The page with what undoes it, for an event whose undo is an act of its own (Event.undone_elsewhere), or its record's (`of`); nil when its
  # extension is not here.
  def undo_elsewhere_path(event, of: nil) = event.eventable_type.constantize.undone_at(event, of:)

  def undo_elsewhere_words(event) = t(event.action, scope: "events.undo.elsewhere")

  # Whose an entry is, for the filter by who acted: an agent's whether or not it relayed the owner (the agent wrote
  # it), and the system's for Brain's own and for a Brain 2 import, which Brain ran.
  def activity_filter(event)
    event.actor_kind.in?(ACTOR_FILTERS) ? event.actor_kind : "system"
  end

  # What the event did, without who: "fechou TASK-0012". Every action the Core and its extensions record has its own
  # line (`activities.actions.<action>`), or, when its words depend on how it went, a line per value of one of its
  # particulars (`activities.variants.<action>.<particular>.<value>`, a failed update by how far it got back), the base
  # line saying only what is always true. Only an action nobody declared, a Brain 2 event kept as history, falls back
  # to a generic verb by its last word.
  def activity_what(event)
    key = activity_line_key(event)

    if key
      template = t(key)
      t(key, **template.scan(/%\{(\w+)\}/).flatten.uniq.to_h { [ it.to_sym, activity_value(event, it) ] })
    else
      t("activities.line_other", verb: activity_other_verb(event), record: activity_record(event))
    end.squish
  end

  # The hard signal an autonomous change rested on (D-01), in words: "card movido para Concluído".
  def activity_evidence_kind(evidence)
    t(evidence.kind, scope: "activities.evidence.kinds") if evidence
  end

  # Where the signal is: the original that holds it, the merged PR or commit, or the owner's own words, a quote kept to
  # one short line (an agent relays it, so it is data).
  def activity_evidence_source(evidence)
    return unless evidence

    if evidence.original
      record_code(evidence.original.code)
    elsif evidence.quote.present?
      t("activities.evidence.quote", quote: evidence.quote.squish.truncate(LINE_VALUE_MAX, omission: "…"))
    elsif (ref = evidence.details.values_at(*Evidence::GIT_DETAILS).compact_blank.first)
      ref.to_s.squish.truncate(LINE_VALUE_MAX, omission: "…")
    end
  end

  # Codes in one short line: the first few, and how many more there are.
  def activity_codes(codes, named: 5)
    [ *codes.first(named), (t("events.undos.refused.more", count: codes.size - named) if codes.size > named) ].compact.join(", ")
  end

  # The particulars an entry's Detalhes never shows, by the record's type: what a goal's or a project's removal keeps for its
  # undo, up to 200 records that every open page would be sent (their codes are in `removed`); a folder's path, which a
  # screen never shows (L-07, ADR-0017 item 7), though a repository's removal keeps it for its undo, and an extension's install to read it again, and a moved file's capture the place it
  # goes back to. An older event that still has it is shown without it too. What Brain read for a report is on the report's page, and is not
  # sent again here, whole, before and after.
  HIDDEN_PARTICULARS = { "Goal" => %w[ inside folder_before folder_after ], "Project" => %w[ inside ], "Repository" => %w[ path ],
    "Backup::Restore" => %w[ words left ], "Original" => %w[ moved_from moved moved_back move_back_refused ],
    "Export" => %w[ folder ], "Preference" => %w[ folder_before folder_after ], "Extension" => %w[ path ] }.freeze

  def activity_fields(event)
    particulars = event.particulars.except(*HIDDEN_PARTICULARS.fetch(event.eventable_type, []))
      .transform_values { it.is_a?(Hash) ? it.except("export_folder", ExtensionRecord::READ) : it }

    { action: event.action, presence: event.presence, prov: event.prov, source: event.source, quote: event.quote,
      particulars: (particulars.to_json if particulars.present?) }
      .compact_blank.transform_keys { t(it, scope: "activities.fields") }
  end

  private
    def reads_as_undo?(event) = event.undoes_event && !event.action.approval_withdrawn?

    # What he did from a phone of his says which: its name of today, which the row keeps once it was taken away (ADR-0035 item 10). What
    # Brain did because of it is Brain's.
    def activity_who(event, in_a_line: false)
      who = t(event.actor_kind, scope: "activities.who", name: event.actor_name.present? ? Gate::Line.id(event.actor_name) : t("activities.who.unnamed"))
      return who unless event.device && event.presence == "owner"

      t(in_a_line ? "from_a_phone_line" : "from_a_phone", scope: "activities.who", who:, device: event.device.name)
    end

    # The action's line: the variant its particulars name, or its own line; none for an action nobody declared.
    def activity_line_key(event)
      base = "activities.actions.#{event.action}"
      return unless I18n.exists?(base)

      variants = I18n.t("activities.variants.#{event.action}", default: {})
      variant = variants.each_key.find { variants.dig(it, event.particulars[it.to_s].to_s.to_sym).is_a?(String) }
      variant ? "activities.variants.#{event.action}.#{variant}.#{event.particulars[variant.to_s]}" : base
    end

    # A line's value: the record, or the event's own particular (a code, a slug, a version), squished to one short
    # line; one an older event lacks reads as the action's own word for it (`activities.missing_in.<action>`, where a
    # name means something else: a merge's `from` is a task, an update's a version), or as `activities.missing`, never
    # as a blank or a raw key.
    def activity_value(event, name)
      return activity_record(event) if name == "record"

      value = name == "approved" ? activity_approved(event) : event.particulars[name]
      value = value.join(", ") if value.is_a?(Array)
      if value.is_a?(String) || value.is_a?(Numeric)
        value.to_s.squish.truncate(LINE_VALUE_MAX, omission: "…").presence
      end || t(name, scope: [ :activities, :missing_in, event.action.to_sym ], default: t(name, scope: "activities.missing"))
    end

    # What an approval was of, from its own event (Approval#state): the act a gate asked about, by its command's name and the
    # code of its record; without a command, the record, or what goes out by a door. Nil when the event names none of them.
    def activity_approved(event)
      command, approvable = event.particulars.values_at("command", "approvable").map(&:to_s)
      code = approvable if Codes.parse(approvable) == approvable

      if command.present?
        act = activity_approved_act(command)
        code ? t("activities.approved_of", act:, code:) : act
      elsif approvable.present? && !approvable.match?(/#\d+\z/)
        code || t("activities.approved_act", act: t("activities.approved_door", door: approvable))
      end
    end

    # A command's short name: its own, or the words its gate's dialog has for it, or an extension's summary of it; a command
    # this Brain does not know any more is just an act.
    def activity_approved_act(command)
      name = I18n.t("activities.approved.#{command}", default: [ :"gates.acts.#{command}", "" ])
      name = ExtensionCommand.all.find { it.name == command }&.declaration&.summary unless name.is_a?(String) && name.present?

      name ? t("activities.approved_act", act: name.truncate(ACT_MAX, omission: "…")) : t("activities.missing.approved")
    end

    # An undeclared action's generic verb: the longest of `other_verbs` its last words are, or "mudou".
    def activity_other_verb(event)
      verbs = t("activities.other_verbs")
      verb = verbs.keys.map(&:to_s).select { event.action.to_s.end_with?("_#{it}") }.max_by(&:size)

      verb ? verbs[verb.to_sym] : t("activities.verb_other")
    end

    # A live job's run has no code the drawer shows: its line names the job (Run.title_of). P4-10 gave the run a
    # `run-<id>` code — what the prompt and a question carry — and it never becomes a word of the drawer.
    def activity_record(event)
      (event.code.presence unless event.eventable_type == "Run") ||
        t(event.eventable_type.to_s.demodulize.underscore.presence || "other", scope: "activities.records", default: t("activities.records.other"),
          title: (Run.title_of(event.particulars["kind"]) if event.eventable_type == "Run"))
    end
end

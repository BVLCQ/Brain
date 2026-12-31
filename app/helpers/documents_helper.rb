# Documentos' and the reader's words and marks: an original's kind as a chip, a tab that is a link with its count, where
# an original in the inbox stands, and the reader's line under the title.
module DocumentsHelper
  # The kinds' tones, as the prototype's chips: meetings in blue, audio and video in yellow; the rest plain (the
  # prototype's grey for snapshots reads under AA as a soft badge, so they stay plain too).
  KIND_TONES = { "meetings" => "badge-info", "videos" => "badge-warning" }.freeze

  def document_kind_chip(kind)
    tag.span t(kind, scope: "documents.kinds"), class: "badge badge-soft badge-sm text-xs #{KIND_TONES.fetch(kind, "badge-ghost")}"
  end

  # A tab that is a link to its own page, with how many it holds; the active one is marked for screen readers too, and
  # the others take the muted colour, as daisyUI's faded tab text reads under AA (E-19).
  def documents_tab_link(label, path, active:, count: nil)
    link_to path, class: class_names("tab gap-2", "tab-active": active, "text-muted": !active), aria: { current: ("page" if active) } do
      safe_join [ label, (tag.span(count, class: "badge badge-ghost badge-sm text-xs") if count) ].compact, " "
    end
  end

  # What the drop zone holds a send to before anything goes, with the model's own numbers and words (Original::Drop::Received).
  def drop_zone_limits
    files, bytes = Original::Drop::Plan::MAX_FILES, Original::Drop::Plan::MAX_BYTES

    { drop_zone_max_files_value: files, drop_zone_max_bytes_value: bytes,
      drop_zone_no_files_value: drop_refusal(:files_blank), drop_zone_sending_value: t("documents.drop_zone.sending"),
      drop_zone_too_many_files_value: drop_refusal(:too_many_files, max: files),
      drop_zone_too_many_bytes_value: drop_refusal(:too_many_bytes, max: bytes / 1.gigabyte),
      drop_zone_folders_value: t("documents.drop_zone.folders", names: "%{names}"),
      drop_zone_wait_value: t("documents.drop_zone.wait"), drop_zone_unanswered_value: t("documents.drop_zone.unanswered") }
  end

  def document_state(state)
    t(state, scope: "documents.states") if state
  end

  # How the original came into Brain (E-16, P3-12b): the owner's send, in person or relayed with his words, or the
  # sender's own — an agent's note or capture is said as his. Beside each inbox row and on the reader's line.
  def document_origin(origin, sent_by_owner)
    t(origin, scope: "documents.origins.#{sent_by_owner ? "owner" : "agent"}")
  end

  # "reunião · qui 10/12 · 2 pessoas · enviado por você", and where the original stands when it is not processed.
  def document_reader_line(reading)
    original = reading.original
    status = if original.inbox?
      t("documents.show.in_inbox")
    elsif original.discarded?
      t("documents.show.discarded", reason: original.discard_reason)
    end

    [ t(original.kind, scope: "documents.kinds"), day_label(reading.date), t("documents.show.people", count: reading.people.size),
      document_origin(original.origin, reading.sent_by_owner?), status ].compact.join(" · ")
  end

  private
    def drop_refusal(key, **details)
      Form::Definition.owner_words(Original.refusal(:captured, key, **details).message)
    end
end

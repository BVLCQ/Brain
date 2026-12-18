# How a record reads wherever a page lists it (ui-style.md §4, §7): its code as a chip that opens its page, its
# provenance as a mono chip, its source, a day as the owner reads it ("seg 14/12", "há 4 dias") and a person's
# initials. Início, Pessoas, Decisões, Conquistas and Linha do tempo share them.
module RecordsHelper
  # A record's code as a chip that opens its page (a code with no page of its own stays a chip), its title on hover.
  # `data:` goes on the link: inside a Turbo frame, `turbo_frame: "_top"` opens the page as the page.
  def record_code(code, title = nil, data: nil)
    if (path = Nav.record_path(code))
      link_to code, path, class: "b-code", title:, data:
    else
      tag.span code, class: "b-code", title:
    end
  end

  # Where a fact came from (C-05): `[observado]`, `[doc]`…
  def provenance_chip(prov)
    tag.span "[#{prov}]", class: "badge badge-ghost badge-sm font-mono text-xs" if prov.present?
  end

  # A record's source: an original Brain holds opens in the reader, another code stays a chip, and anything else (the
  # panel, a conversation) is said in words.
  def record_source(source, held:)
    if (code = Codes.parse(source))
      held.include?(code) ? link_to(code, Nav.record_path(code), class: "b-code") : tag.span(code, class: "b-code")
    else
      tag.span source, class: "text-sm"
    end
  end

  # "seg 14/12", in PT-BR (ui-style.md §7).
  def day_label(date)
    "#{t("records.weekdays")[date.wday]} #{date.strftime("%d/%m")}"
  end

  # "hoje", "ontem", "há 4 dias".
  def relative_day(date)
    days = (Current.today - date).to_i

    case days
    when 0 then t("records.relative.today")
    when 1 then t("records.relative.yesterday")
    else days.positive? ? t("records.relative.ago", count: days) : t("records.relative.ahead", count: -days)
    end
  end

  # A person as their initials in a round avatar (ui-style.md §4: people have no photos).
  def person_avatar(name, size: "w-8")
    initials = name.to_s.split.filter_map { it[/\p{L}/] }.first(2).join.upcase

    tag.div class: "avatar avatar-placeholder shrink-0", aria: { hidden: true } do
      tag.div(tag.span(initials, class: "text-xs"), class: "#{size} rounded-full bg-neutral text-neutral-content")
    end
  end
end

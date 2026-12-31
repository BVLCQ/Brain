# Prints an agent's text (E-22, M-06, U13; STYLE.md › Agent text is untrusted): the sections, lists, paragraphs and
# code spans AgentText read, built from tag helpers, so every piece of the agent's text goes through Rails' escaping and
# nothing is ever marked safe here. A code becomes a tag only when AgentText found its record; its title and status are
# the record's. The first `open` sections show; the others wait behind "Mostrar tudo", a native disclosure.
module AgentTextHelper
  def agent_text(text, open: AgentText::OPEN_SECTIONS, heading: :h3)
    preamble, titled = text.sections.partition { it.title.nil? }

    tag.div class: "flex flex-col gap-3", data: { agent_text: true } do
      safe_join [
        *preamble.map { agent_text_blocks(it.blocks) },
        *titled.first(open).map { agent_text_section(it, heading) },
        (agent_text_more(titled, open, heading) if titled.size > open)
      ].compact
    end
  end

  private
    def agent_text_section(section, heading)
      tag.section class: "flex flex-col gap-1", data: { agent_text_section: true } do
        safe_join [ tag.public_send(heading, agent_text_line(section.title), class: "text-xs font-semibold uppercase tracking-wider text-muted"),
          agent_text_blocks(section.blocks) ]
      end
    end

    def agent_text_more(titled, open, heading)
      summary = tag.summary(class: "btn btn-ghost btn-sm w-fit text-sm") do
        safe_join [ tag.span(t("agent_text.more", count: titled.size), class: "group-open:hidden"),
          tag.span(t("agent_text.less"), class: "hidden group-open:inline") ]
      end
      rest = tag.div(class: "mt-3 flex flex-col gap-3") { safe_join(titled.drop(open).map { agent_text_section(it, heading) }) }

      tag.details safe_join([ summary, rest ]), class: "group", data: { agent_text_more: true }
    end

    def agent_text_blocks(blocks)
      safe_join(blocks.map do |block|
        case block
        when AgentText::Paragraph then tag.p(agent_text_lines(block.lines))
        when AgentText::Label then tag.p(agent_text_line(block.line), class: "font-semibold")
        when AgentText::List
          items = safe_join(block.items.map { tag.li(agent_text_lines(it)) })
          block.ordered ? tag.ol(items, class: "list-decimal flex flex-col gap-1 pl-5") : tag.ul(items, class: "list-disc flex flex-col gap-1 pl-5")
        end
      end)
    end

    def agent_text_lines(lines)
      safe_join(lines.map { agent_text_line(it) }, tag.br)
    end

    def agent_text_line(pieces)
      safe_join(pieces.map do |piece|
        case piece
        when AgentText::Text then Gate::Line::Marks.visible(piece.text)
        when AgentText::Code then tag.code(Gate::Line::Marks.visible(piece.text), class: "rounded-field bg-base-200 px-1 font-mono text-sm")
        when AgentText::Tag then agent_text_tag(piece)
        end
      end)
    end

    # The code as a chip that opens its record, with the record's title for the eye (hover) and for screen readers, and
    # a late or blocked status beside it. The chip leaves any frame it is drawn in as the page (`turbo_frame: "_top"`,
    # pitfall 54, as the recall answer's codes are): the panel's frame has none of the records' pages.
    def agent_text_tag(record)
      label = Gate::Line::Marks.visible([ record.title, record.status ].compact_blank.join(" · "))
      chip = link_to(record.path, class: "b-code", title: label.presence, data: { agent_tag: record.code, turbo_frame: "_top" }) do
        safe_join [ record.code, (tag.span(" · #{label}", class: "sr-only") if label.present?) ].compact
      end

      if record.tone
        tag.span(class: "inline-flex items-center gap-1") do
          chip + tag.span(record.status, class: class_names("badge badge-soft badge-sm text-xs", "badge-error": record.tone == :late,
            "badge-warning": record.tone == :blocked), aria: { hidden: true })
        end
      else
        chip
      end
    end
end

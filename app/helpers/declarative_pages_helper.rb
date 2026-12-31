# What a package's page shows (extension_pages/declarative). A label and a text are a stranger's or an agent's words, so each is in the
# quotation marks that say so; a number, a date and a yes are Brain's reading of a typed value.
module DeclarativePagesHelper
  CARD_TEXT = 120
  WORDS, LABEL = Brain::Extensions::Declarative::Screens::Card.then { [ it::Words, it::Label ] }

  # A word of the package's: one line that holds no quotation mark, since it was judged as the package loaded (Texts), so the marks around
  # it are Brain's; those of a package that ships with Brain need none. What a record says is judged by nobody, and goes through `theirs`.
  def package_word(label) = tag.bdi(Brain::Extensions.registry.worded(@page.extension, label))

  # What names a record: somebody's words, unless Brain wrote them, as it does of a reading. One that is none, of a type that became one, has
  # the title it was typed with; and so may a reading whose type is none any more.
  def package_title(card, text = card.title) = card.type.snapshot && card.reading ? tag.bdi(text) : theirs(text)

  # Whether a value is somebody's words on a record whose numbers are Brain's, which is said beside it, as its file says it.
  def package_beside_brains?(card, shown) = card.reading.present? && shown.value.is_a?(WORDS) && card.type.fields[shown.name]&.type == "text" && shown.name != card.type.snapshot&.title

  # The form of a package's command, to be drawn on its page.
  def package_form(command)
    served = ExtensionCommand.new(Brain::Extensions.registry.command(command.key))
    Form::Definition.new(served.declaration, url: served.path, method: served.verb.to_sym, back: nil)
  end

  # The command whose form a page draws, when whoever reads it may send it: on a phone, only what the package opened to one.
  def package_creates(command) = (command if command && package_form(command).then { within_reach?(it.url, it.method) })

  # What he may press on a record: its moves, its form to edit, and making it again. The same, on a phone.
  def package_acts(card)
    edit, again = card.edit, card.again
    [ card.moves.select { within_reach?(it.command.path, :post) }, (edit if edit && within_reach?(edit.path)), (again if again && within_reach?(again.command.path, :post)) ]
  end

  # Where the first record of an empty page comes from: its form, the computer when the form is only there, or his agent.
  def package_next_step(command, form:)
    if command.nil? then t("extension_pages.declarative.board.empty.agent")
    elsif package_creates(command) then form
    else t("extension_pages.declarative.board.empty.computer")
    end
  end

  def package_permissions = Extension::Permissions.new([ Brain::Extensions.registry.manifest(@page.extension) ]).lines

  def package_templates = Brain::Extensions.registry.package(@page.extension).templates

  # The template he chose to export, by its place in the package's list, which the links of the page carry on. A page drawn under
  # a form of the Core's (Arquivos › Ligar) asks for nothing.
  def package_template_asked = @asked.to_h["modelo"].try(:to_i) || 0

  # The page of the package, or one of its records by its code, with what else the address asks for.
  def package_address(code = nil, **asked)
    asked = { modelo: package_template_asked.nonzero?, **asked }.compact
    [ [ @page.entry.attributes[:path], *code ].join("/"), asked.to_query.presence ].compact.join("?")
  end

  # What tells this page from every other: its path, which is one package's alone, and the column of its board when it is one.
  def package_page(column) = [ @page.entry.attributes[:path], *({ coluna: column.place }.to_query if column) ].join("?")

  # A control for a press of the package's, whose answer takes the place of the page he pressed it on, even when he has moved on meanwhile.
  # `of_item` is for one of many items: its key is there while the item is the selected one.
  def package_press(press, label, command:, style:, of_item: false)
    options = { params: press.params, form: { class: "contents", data: { turbo_action: "replace" } }, class: "btn h-auto max-w-full whitespace-normal wrap-anywhere #{style}" }

    if of_item
      button_to(press.command.path, **options, data: { command:, card_move: press.to, **(press.key ? row_hotkey_data(press.key) : {}) }.compact) { label }
    else
      hotkey_button_to(press.command.path, key: press.key, **options, data: { command: }) { label }
    end
  end

  # The button of a package's command on a page of the Core's (Extension::PageActs), which leads to the record it makes. Nothing else there
  # says whose it is, so a stranger's names its extension; both words are in the quotation marks that say they are not Brain's.
  def page_act_button(act, style:, about: nil)
    type, registry = act.command.type, Brain::Extensions.registry
    label, extension = [ type.label, registry.manifest(type.extension).title ].map { tag.bdi(registry.worded(type.extension, it)) }
    words = t(registry.package(type.extension).official? ? "ours_html" : "theirs_html", scope: "extension_pages.page_acts", label:, extension:)

    hotkey_button_to(act.command.path, key: act.key, params: act.params, form: { class: "contents" },
      class: "btn h-auto max-w-full whitespace-normal wrap-anywhere #{style}", data: { command: "page-act", hotkey_about: about }) { tag.span(words) }
  end

  # The day of a record on a timeline, with its year when it is not this one's.
  def package_day(date)
    date.year == Current.today.year ? timeline_day(date) : "#{timeline_day(date)}/#{date.year}"
  end

  # A value of a card, on one short line.
  def package_value(shown)
    case shown.value
    when true, false then t("extension_records.template.#{shown.value}")
    when Date then day_label(shown.value)
    when LABEL then package_word(shown.value)
    when WORDS then theirs(shown.value.truncate(CARD_TEXT, omission: "…"))
    else shown.value
    end
  end

  # The same on the record's own page: whole, a date with how far it is, and a link to the record it names.
  def package_field(shown)
    if shown.failed then tag.span(t("extension_pages.declarative.record.failed"), class: "text-muted")
    elsif shown.value.nil? then tag.span(t("extension_pages.declarative.record.empty"), class: "text-muted")
    elsif shown.gone then safe_join([ theirs(shown.value), " ", t("extension_pages.declarative.record.gone") ])
    elsif shown.code then record_code(shown.code)
    elsif shown.person then link_to(shown.value, person_path(shown.person), class: "link")
    elsif shown.value.is_a?(Date) then "#{day_label(shown.value)} · #{relative_day(shown.value)}"
    elsif shown.value.is_a?(WORDS)
      line = Gate::Line.theirs(shown.value)
      safe_join([ gate_line(line), gate_whole(line) ])
    else package_value(shown)
    end
  end
end

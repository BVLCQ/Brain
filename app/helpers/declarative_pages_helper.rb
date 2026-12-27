# What a package's page shows (extension_pages/declarative). A label and a text are a stranger's or an agent's words, so each is in the
# quotation marks that say so; a number, a date and a yes are Brain's reading of a typed value.
module DeclarativePagesHelper
  CARD_TEXT = 120
  WORDS = Brain::Extensions::Declarative::Screens::Card::Words

  # A word of the package's: one line that holds no quotation mark, since it was judged as the package loaded (Texts), so the marks around
  # it are Brain's. What a record says is judged by nobody, and goes through `theirs`.
  def package_word(label) = tag.bdi("“#{label}”")

  # The form of a package's command, to be drawn on its page.
  def package_form(command)
    served = ExtensionCommand.new(Brain::Extensions.registry.command(command.key))
    Form::Definition.new(served.declaration, url: served.path, method: served.verb.to_sym, back: nil)
  end

  def package_permissions = Extension::Permissions.new([ Brain::Extensions.registry.manifest(@page.extension) ]).lines

  def package_templates = Brain::Extensions.registry.packages.fetch(@page.extension).templates

  # A value of a card, on one short line.
  def package_value(shown)
    case shown.value
    when true, false then t("extension_records.template.#{shown.value}")
    when Date then day_label(shown.value)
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
    elsif shown.value.is_a?(Date) then "#{day_label(shown.value)} · #{relative_day(shown.value)}"
    elsif shown.value.is_a?(WORDS)
      line = Gate::Line.theirs(shown.value)
      safe_join([ gate_line(line), gate_whole(line) ])
    else package_value(shown)
    end
  end
end

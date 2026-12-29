# What an export says (spec/06 §4, J-03): a title, the day it was made (E-18), an opening, sections of paragraphs, lists
# and tables, and the sources, the only place a code is written. A kind builds it, never a view, and the Core's two
# renderers write it: Export::Markdown and Export::Page. `kept` is one made of what a record keeps of an earlier day, which its own text
# dates: Brain says of it when it was exported, and never that it shows that day. `whole` is the records themselves, as JSON, of the kind that takes
# them out (Extension::Records), whose texts keep their codes: `prose` is what goes over them in Export::Prose's place.
#
# Its reader has no Brain, and its texts may be an agent's (M-06). So whatever a kind hands over goes through
# Export::Prose here, once for every kind: a code in a text gives way to the title of its record.
#
#   goal.export_document.files  # => { "html" => "<!DOCTYPE html>…", "md" => "# Primeiro ponto sem sustos…" }
class Export::Document < Data.define(:title, :exported_on, :intro, :sections, :sources, :kept, :whole)
  Section = Data.define(:heading, :blocks) do
    def told_by(prose) = with(heading: prose.line(heading), blocks: blocks.map { it.told_by(prose) })
  end

  Paragraph = Data.define(:text) do
    def told_by(prose) = with(text: prose.text(text))
  end

  List = Data.define(:items) do
    def told_by(prose) = with(items: items.map { prose.line(it) })
  end

  # `filter` is the place of the column the page offers as a choice (a state), or nil.
  Table = Data.define(:columns, :rows, :filter) do
    def initialize(columns:, rows:, filter: nil) = super

    def told_by(prose)
      with(columns: columns.map { prose.line(it) }, rows: rows.map { |cells| cells.map { prose.line(it) } })
    end
  end

  Source = Data.define(:code, :title)

  def initialize(title:, exported_on:, sources:, intro: nil, sections: [], kept: false, whole: nil, prose: Export::Prose.new(sources))
    super(title: prose.line(title), exported_on:, intro: prose.text(intro).presence, sections: sections.map { it.told_by(prose) },
      sources: sources.map { it.with(title: Export::Prose.cleaned_line(it.title)) }, kept:, whole:)
  end

  # The line under the title, in both formats.
  def dated(on = exported_on) = I18n.t(kept ? "exported_on_kept" : "exported_on", scope: "exports.document", date: on.strftime("%d/%m/%Y"))

  # Both formats, always (J-03): when one cannot be made there is neither, so nobody writes half an export.
  def files(**page)
    { "html" => Export::Page.new(self, **page).to_html, "md" => Export::Markdown.new(self).to_s }
  end

  # What the page's own search and filters read: its tables' cells, in the order the page draws them.
  def data
    { "tables" => sections.flat_map(&:blocks).grep(Table).map { { "filter" => it.filter, "rows" => it.rows } } }
  end
end

# Text an agent wrote (E-22, M-06, U13; Brain 2's briefHtml in core.js): the daily brief, a summary, a note. It is
# untrusted, so it is read, never run: this reads its minimal Markdown into sections, blocks and pieces of plain text,
# and the agent_text helper prints them through Rails' escaping. Only `#`/`##` sections, lists, paragraphs, code spans
# and record codes mean anything; every other character is text.
#
# A code in the text (`TASK-0908`) becomes a tag only when it names a record Brain holds: its title, its status and its
# page come from that record, never from the prose. A line with a code span left open (a stray backtick) is shown as
# the agent wrote it, as plain text, and the rest of the text still renders (Brain 2 #240).
#
#   AgentText.new("## Hoje\n- TASK-0908 está atrasada").sections.first.blocks.first.items.first
#   # => [[#<data Tag code: "TASK-0908", title: "Fechar o cardápio de Natal", status: "venceu há 2d", tone: :late …>, #<data Text …>]]
class AgentText
  Section = Data.define(:title, :blocks)
  Paragraph = Data.define(:lines)
  List = Data.define(:ordered, :items)
  Label = Data.define(:line)

  Text = Data.define(:text)
  Code = Data.define(:text)
  Tag = Data.define(:code, :title, :status, :tone, :path)

  # Sections shown open before "Mostrar tudo" (spec/04 §4).
  OPEN_SECTIONS = 3

  # Terminal escapes (CSI, OSC, which never takes more than its own line, and any other ESC sequence), C0 and C1 controls but the line
  # breaks, DEL, and the bidi overrides that can make text read in another order than it is stored.
  ESCAPES = /\e\[[0-?]*[ -\/]*[@-~]|\e\][^\a\e\n\r\u000b\u000c\u0085\u2028\u2029]*(?:\a|\e\\)?|\e[@-_]?/
  CONTROLS = /[\u0000-\u0008\u000e-\u001f\u007f-\u0084\u0086-\u009f\u202a-\u202e\u2066-\u2069]/
  # Every line break Unicode has: U+0085, U+2028 and the form and line feeds end a line; U+2029 ends a paragraph.
  LINE_BREAKS = /\r\n?|[\u000b\u000c\u0085\u2028]/

  HEADING = /\A(\#{1,6})[ \t]+(.+?)[ \t#]*\z/
  ITEM = /\A[ \t]*(?:([-*+])|(\d{1,3})[.)])[ \t]+(.*)\z/
  RULE = /\A {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*\z/
  QUOTE = /\A {0,3}> ?/

  attr_reader :sections

  # Several texts read together (a question and its thread): the codes they all name are looked up in one pass, so a
  # page of them asks the same number of queries however many texts there are.
  def self.read_all(bodies)
    tags = Tags.new(bodies.flat_map { new(it, tags: {}).codes }.uniq).to_h
    bodies.map { new(it, tags:) }
  end

  # `tags` are the codes' tags when the caller looked them up already; otherwise the text looks up its own.
  def initialize(body, tags: nil)
    @lines = clean(body).split("\n")
    @refs = []
    @sections = resolve(parse, tags)
  rescue StandardError => error
    Rails.logger.warn("AgentText fell back to plain text: #{error.class} #{Brain::Commands::Logged.place(error)}")
    @sections = plain
  end

  # The sections with a title; the text before the first one is not counted.
  def titled_sections
    sections.select(&:title)
  end

  # The whole text as one plain line, cleaned (no escapes, controls or odd line breaks), for a title or a sentence.
  def line
    @lines.to_a.join(" ").squish
  end

  # Every code the text names, in its current form.
  def codes
    @refs.filter_map { it[:ref] }.uniq
  end

  private
    def clean(body)
      body.to_s.dup.force_encoding(Encoding::UTF_8).scrub("").gsub(ESCAPES, "").gsub(LINE_BREAKS, "\n")
        .gsub("\u2029", "\n\n").gsub(CONTROLS, "").gsub("\t", "  ")
    end

    # The whole text, line by line, as the agent wrote it.
    def plain
      [ Section.new(title: nil, blocks: [ Paragraph.new(lines: @lines.to_a.reject(&:blank?).map { [ Text.new(text: it.strip) ] }) ]) ]
    end

    def parse
      lines = drop_title(@lines)
      sections = [ { title: nil, blocks: [] } ]
      block = nil

      lines.each do |line|
        if line.blank? || RULE.match?(line)
          block = nil
        elsif (heading = HEADING.match(line))
          block = nil
          if heading[1].size <= 2
            sections << { title: inline(heading[2]), blocks: [] }
          else
            sections.last[:blocks] << Label.new(line: inline(heading[2]))
          end
        elsif (item = ITEM.match(line))
          ordered = item[2].present?
          unless block&.fetch(:kind) == :list && block[:ordered] == ordered
            block = { kind: :list, ordered:, items: [] }
            sections.last[:blocks] << block
          end
          block[:items] << [ inline(item[3]) ]
        elsif block&.fetch(:kind) == :list
          block[:items].last << inline(line.sub(QUOTE, "").strip)
        elsif block
          block[:lines] << inline(line.sub(QUOTE, "").strip)
        else
          block = { kind: :paragraph, lines: [ inline(line.sub(QUOTE, "").strip) ] }
          sections.last[:blocks] << block
        end
      end

      sections.reject { it[:blocks].empty? }
    end

    # A leading `# Title` line names the text; the card it sits in has its own title (Brain 2's bdTitle).
    def drop_title(lines)
      first = lines.index(&:present?)
      if first && lines[first].match?(/\A#[ \t]+\S/)
        lines.drop(first + 1)
      else
        lines
      end
    end

    # A line's pieces: plain text, code spans and record codes. A code span left open makes the whole line plain text.
    def inline(line)
      pieces = []
      rest = line

      while (open = rest.match(/`+/))
        pieces.concat(words(open.pre_match))
        close = open.post_match.match(/(?<!`)#{open[0]}(?!`)/)
        return [ Text.new(text: line) ] if close.nil? || close.pre_match.strip.empty?

        pieces << code_span(close.pre_match.strip)
        rest = close.post_match
      end

      pieces.concat(words(rest))
    end

    def code_span(text)
      if text.match?(code_pattern(anchored: true))
        ref(text)
      else
        Code.new(text:)
      end
    end

    # Every other piece of the split is a code.
    def words(text)
      @between_codes ||= /(#{code_pattern})/
      text.split(@between_codes).each_with_index.filter_map do |piece, index|
        if index.odd? then ref(piece)
        elsif !piece.empty? then Text.new(text: piece)
        end
      end
    end

    # The current forms of the codes whose records have a page (Nav::RECORD_AREAS), as whole words.
    def code_pattern(anchored: false)
      @code_patterns ||= {}
      @code_patterns[anchored] ||= begin
        code = /(?:#{Regexp.union(Nav::RECORD_AREAS.keys).source})-[0-9]+(?:\.[0-9]+)?/i
        anchored ? /\A#{code.source}\z/i : /(?<![\p{Alnum}_-])#{code.source}(?![\p{Alnum}_])/i
      end
    end

    def ref(text)
      { ref: Codes.parse(text), text: }.tap { @refs << it }
    end

    # Every code the text names, looked up together; a code no record holds stays the text the agent wrote.
    def resolve(sections, tags)
      tags ||= Tags.new(codes).to_h

      sections.map do |section|
        Section.new(title: section[:title]&.then { pieces(it, tags) }, blocks: section[:blocks].map { block(it, tags) })
      end
    end

    def block(block, tags)
      case block
      in Label(line:) then Label.new(line: pieces(line, tags))
      in { kind: :list, ordered:, items: } then List.new(ordered:, items: items.map { |lines| lines.map { pieces(it, tags) } })
      in { kind: :paragraph, lines: } then Paragraph.new(lines: lines.map { pieces(it, tags) })
      end
    end

    # The line with each code its tag, or its text when no record holds it; neighbouring text joins into one piece.
    def pieces(line, tags)
      line.map { it.is_a?(Hash) ? tags[it[:ref]] || Text.new(text: it[:text]) : it }
        .chunk_while { |one, other| one.is_a?(Text) && other.is_a?(Text) }
        .map { |run| run.first.is_a?(Text) ? Text.new(text: run.sum("", &:text)) : run.sole }
    end
end

# Brain's marked block in a config file that has comments (TOML, YAML): the lines from the opening mark to the closing
# one. The marks are Brain 3's own, never Brain 2's (`# >>> brain: …` and `# <<< brain <<<`), so neither removes the
# other's block.
module Harness::Registration::Block
  OPEN = "# >>> Brain 3 · servidor MCP gerenciado em Configurações › Agentes >>>"
  CLOSE = "# <<< Brain 3 <<<"

  extend self

  # The block's line range in `lines`, or nil when there is none. A mark without its pair, or two blocks, is a block
  # someone edited: Brain does not guess where it ends.
  def find(lines)
    opens, closes = [ OPEN, CLOSE ].map { |mark| lines.each_index.select { lines[it].strip == mark } }

    if opens.empty? && closes.empty?
      nil
    elsif opens.one? && closes.one? && opens.first < closes.first
      opens.first..closes.first
    else
      raise Harness::Refused.new(:damaged)
    end
  end

  # The file's lines without the block, and the block's range in the file.
  def split(text)
    lines = text.lines
    range = find(lines)
    [ range ? lines[0...range.begin] + lines[(range.end + 1)..] : lines, range ]
  end

  # The text without these lines, and what puts them back: themselves, where they were, and what the file was left as (P9-03b).
  def cut(text, range)
    lines = text.lines
    left = [ *lines[0...range.begin], *lines[(range.end + 1)..] ].join
    [ left, { "at" => range.begin, "text" => lines[range].join, "left" => Digest::SHA256.hexdigest(left) } ]
  end

  # Where they were while the file is as it was left, else at the line the block gives.
  def paste(text, kept)
    lines = text.lines
    at = Digest::SHA256.hexdigest(text) == kept["left"] ? kept["at"] : yield(lines)
    before = lines[0...at].join
    before += "\n" unless before.empty? || before.end_with?("\n")
    after = lines[at..].join
    before + kept["text"] + ("\n" unless after.empty? || kept["text"].end_with?("\n")).to_s + after
  end

  # Lines, marked, each ending in a newline, at an indent.
  def wrap(lines, indent: "")
    [ OPEN, *lines, CLOSE ].map { "#{indent}#{it}\n" }
  end
end

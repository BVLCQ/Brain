# The codes of Brain's own records in what a one-pager says, each with its title beside it (`TASK-0146: Trocar o forno`), since who reads it on
# Drive has no Brain (spec/06 §7). A code no record holds stays as it was written, and so do one that has its title already and an address.
class Doors::OnePager::Spelling
  def initialize(texts)
    codes = texts.flat_map { it.gsub(Export::Prose::ADDRESS, "").scan(Export::Prose.codes) }.filter_map { Codes.parse(it) }.uniq
    tagged, others = AgentText::Tags.new(codes).to_h, Brain::Extensions.find_records(codes)
    @titles = codes.index_with { |code| Doors::OnePager::Layout.plain(tagged[code]&.title || others[code]&.fetch("title", nil)).presence }.compact
  end

  def of(text)
    text.gsub(Regexp.union(Export::Prose::ADDRESS, Export::Prose.codes)) do |found|
      title = @titles[Codes.parse(found)] unless found.start_with?("://")
      title && !Regexp.last_match.post_match.start_with?(": #{title}") ? "#{Codes.parse(found)}: #{title}" : found
    end
  end
end

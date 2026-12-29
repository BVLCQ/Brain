# The codes of Brain's own records in what a one-pager says, each with its title beside it (`TASK-0146: Trocar o forno`), since who reads it on
# Drive has no Brain (spec/06 §7). A code no record holds stays as it was written, and so do one that has its title already and an address.
#
# The first time a text names another record that has a one-pager of its own, the address of that one is written out after the title, in parentheses, as an address of
# the Detalhamento is: it is text, so he reads it before his yes, and a line whose address changed is a line that changed. `addresses` answers, for some codes, `{ code => address }`.
class Doors::OnePager::Spelling
  def initialize(texts, addresses: nil)
    codes = texts.flat_map { it.gsub(Export::Prose::ADDRESS, "").scan(Export::Prose.codes) }.filter_map { Codes.parse(it) }.uniq
    tagged, others = AgentText::Tags.new(codes).to_h, Brain::Extensions.find_records(codes)
    @titles = codes.index_with { |code| Doors::OnePager::Layout.plain(tagged[code]&.title || others[code]&.fetch("title", nil)).presence }.compact
    @addresses = addresses && @titles.any? ? addresses.call(@titles.keys) : {}
  end

  # `within` is the code of the record the text is of: it leads nowhere from its own one-pager.
  def of(text, within:)
    @addresses.except(within).reduce(titled(text)) do |told, (code, address)|
      label = "#{code}: #{@titles[code]}"
      told.include?(address) ? told : told.sub(label) { "#{label} (#{address})" }
    end
  end

  private
    def titled(text)
      text.gsub(Regexp.union(Export::Prose::ADDRESS, Export::Prose.codes)) do |found|
        title = @titles[Codes.parse(found)] unless found.start_with?("://")
        title && !Regexp.last_match.post_match.start_with?(": #{title}") ? "#{Codes.parse(found)}: #{title}" : found
      end
    end
end

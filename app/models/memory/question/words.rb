# A text as its words, in order: each as written, folded (`folded`), and where one begins anew after a mark or a pause.
class Memory::Question::Words
  TOKEN = /\p{Word}+(?:-\p{Word}+)*(?:(?<=\d)\.\d+)?/

  delegate :[], :size, :each_index, to: :@words
  attr_reader :folded

  def initialize(text)
    @words, @apart, ends = [], Set.new, 0
    text.to_s.scan(TOKEN) do |word|
      @apart << @words.size if $~.pre_match[ends..].match?(/[^[:space:]]/)
      @words << word
      ends = $~.end(0)
    end
    @folded = @words.map { Folding.fold(it) }
  end

  def apart?(place) = @apart.include?(place)

  # Written as a name is, in a text that is not all in capitals.
  def capital?(place) = place.positive? && !shouted? && @words[place].match?(/\A\p{Lu}/)

  # Whether the word at a place is a name in capitals ("o DAS", "a OS 42", "o IR"), not the small word it is spelled as.
  def name_in_capitals?(place)
    before = Memory::Question::Subject::NAMED_AS_WORDS[@folded[place]] or return false
    (!(size > 2 && shouted?) && @words[place].match?(/\A\p{Lu}+\z/)) || (place.positive? && before.include?(@folded[place - 1]))
  end

  private
    def shouted? = @shouted.nil? ? @shouted = @words.none? { it.match?(/\p{Ll}/) } : @shouted
end

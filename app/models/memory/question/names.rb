# The people a question names (issue #368), found in its words by any name they answer to, accents and case aside: a whole name of
# any length first ("Sônia-demo Contadora"), else a first name, or another word of it written as one, narrowed by the words after it. A
# word in small letters that Brain holds as a thing is the thing first ("a luz"). A name two people share names both,
# and Brain never picks one: `people` has only those it is sure of, and `references` all.
class Memory::Question::Names
  Reference = Data.define(:places, :people, :sure, :words) do
    # A record is of who is named when it is theirs, or when its title says that name, written as one: "conta de luz" names no Luz.
    def in?(title, owner) = people.include?(owner) || (words - title.scan(Memory::Question::Words::TOKEN).grep(/\p{Lu}|-/).map { Folding.fold(it) }).empty?
  end

  JOINING = %w[ de da do dos das e ].freeze

  attr_reader :references

  def initialize(words, held:)
    @words, @folded, @held = words, words.folded, held
    @references = []
    place = 0
    while place < words.size
      found = whole(place) || first(place)
      @references << found if found
      place = found ? found.places.last + 1 : place + 1
    end
  end

  # Of the people named beyond doubt, by a name of theirs or by a first name written as one.
  def people = references.select { it.sure && it.people.one? }.flat_map(&:people).uniq

  def places = references.flat_map { it.places.to_a }

  private
    # Two words or more that are somebody's name.
    def whole(place)
      longest.downto(2) do |size|
        people = by_name[@folded[place, size].join(" ")] if place + size <= @words.size
        return reference(place, place + size - 1, people) if people
      end
      nil
    end

    # One word: a name of its own, or the first of somebody's, with whatever of that name follows it.
    def first(place)
      written = written_as_a_name?(place)
      alone, called = by_name[@folded[place]], by_first_name[@folded[place]].to_a
      called = by_other_name[@folded[place]].to_a if written && alone.nil? && called.empty?
      return if small_word?(place) || (alone.nil? && called.empty?) || (!written && @held.common?(@words[place]))

      people, last = alone.to_a | called, place
      ((place + 1)...@words.size).each do |following|
        next if JOINING.include?(@folded[following])

        fewer = people.select { |person| words_of(person).include?(@folded[following]) }
        fewer.any? ? (people, last = fewer, following) : break
      end
      reference(place, last, people, sure: !alone.nil? || written)
    end

    def reference(from, to, people, sure: true)
      Reference.new(places: from..to, people: people.uniq, sure:, words: @folded[from..to] - JOINING)
    end

    # "a", "do", "né": a name this short that is also a small word needs its capital.
    def small_word?(place)
      Memory::Question::Subject::GENERIC.include?(@folded[place]) && (@folded[place].size < Memory::Question::NAME_WORD && !written_as_a_name?(place) || by_name[@folded[place]].nil?)
    end

    def written_as_a_name?(place) = @words.capital?(place)

    # Every name a person answers to, folded, with the people it names; a merged person counts as whoever absorbed them.
    def by_name
      @by_name ||= everyone.each_with_object({}) do |(person, names), index|
        names.each { |words| (index[words.join(" ")] ||= []).then { it << person unless it.include?(person) } }
      end
    end

    def by_first_name
      @by_first_name ||= everyone.each_with_object({}) do |(person, names), index|
        names.each { |words| (index[words.first] ||= []).then { it << person unless it.include?(person) } if words.many? }
      end
    end

    # The words of a longer name that come after the first.
    def by_other_name
      @by_other_name ||= everyone.each_with_object({}) do |(person, names), index|
        names.each { |words| (words.drop(1) - JOINING).each { |word| (index[word] ||= []).then { it << person unless it.include?(person) } } }
      end
    end

    def words_of(person) = (@words_of ||= everyone.group_by(&:first).transform_values { |pairs| pairs.flat_map(&:last).flatten.to_set })[person]

    def longest = @longest ||= everyone.flat_map(&:last).map(&:size).max.to_i

    def everyone
      @everyone ||= Person.includes(:aliases).map do |person|
        [ person.survivor, person.names.excluding(person.email).map { |name| Memory::Question::Words.new(name).folded }.reject(&:empty?) ]
      end
    end
end

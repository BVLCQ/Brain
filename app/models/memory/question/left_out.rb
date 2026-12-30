# Who and what a question leaves out (issue #368), read from its grammar: "tirando a Marina-demo e o gás, o que está atrasado?",
# "o que está atrasado e não é meu?".
#
# - After a word that excepts ("fora", "tirando", "exceto", "menos", "além de", "sem ser"), what it takes, up to the pause or to
#   what is asked.
# - After a "não" that denies whose or which it is: "não é meu", "não está com a Marina-demo", "que não seja o gás", "mas não o gás". And
#   before one that ends what is said: "o gás não, o que mais está atrasado?".
# - A "não" of the state or of something not done yet denies neither, and who is named stays: "a Marina-demo não terminou o quê?",
#   "o que ainda não venceu para mim?".
# - After any other ("não dependem da Marina-demo", "não são só minhas"), who is named, and what a list is asked of, is in doubt: neither
#   asked for nor left out, so that nobody gets as the answer the very thing that was not wanted.
class Memory::Question::LeftOut
  # One of the things left out: all of it must be true of a record, as in "o contrato da Marina-demo". It is `denied` when it is only
  # said of what is asked ("o gás não é meu"), and not which ones are asked for ("que não é meu").
  Item = Data.define(:people, :owner, :things, :denied) do
    def none? = nobody? && things.empty?

    def of?(title, whose)
      (nobody? || people.include?(whose) || (owner && whose.owner?)) && things.all? { Memory::Question::Subject.title_forms(title).intersect?(it) }
    end

    private
      def nobody? = people.empty? && !owner
  end

  OWNER = %w[ meu meus minha minhas eu mim comigo mi mis yo conmigo ].to_set.freeze
  EXCEPTING = /\A(?:fora|exceto|excepto|menos|salvo|(?:tir|descont|desconsider|ignor)ando|excluindo)\z/
  # "Tira as minhas, …": asked for, at the start of what is said.
  EXCEPT = /\A(?:tir|descont|desconsider|ignor|pul)[ae]\z|\A(?:exclu[ai]|esquec[ea])\z/
  EXCEPTING_OF = %w[ alem excecao ].to_set.freeze
  EXCEPTING_WITHOUT = %w[ ser contar incluir considerar ].to_set.freeze
  # "Pelo menos", "mais ou menos", "está tirando a nota": no exception.
  NOT_EXCEPTING_AFTER = %w[ pelo ao ou esta estao ta tao estou to ].to_set.freeze

  OF = %w[ de da do das dos ].to_set.freeze
  AND = %w[ e ou nem ].to_set.freeze
  THAT = %w[ isso isto disso disto aquilo daquilo ].to_set.freeze
  ONLY = %w[ so somente apenas ].to_set.freeze
  ASKING = %w[ que quem quais qual quando onde como quanto quantas quantos se oq ].to_set.freeze
  BEING = %w[ e sao ser seja sejam era eram for forem esta estao ta tao esteja estejam estava estavam fica ficam es son
    sendo contando incluindo considerando ].to_set.freeze
  HAVING = %w[ tem tenho temos ter tinha ha existe existem ].to_set.freeze
  # A verb of what happened, or did not: "não entregou", "não foi feito"; "não inclui" is none.
  DONE = /\A(?:\p{L}{2,}(?:(?<!u)i|ou|eu|iu|[aei]ram|[ai]d[oa]s?)|fez|fiz|veio|trouxe|disse|quis|entregues?|feit[oa]s?|pag[oa]s?|pront[oa]s?)\z/

  attr_reader :items, :places

  def initialize(words, references:, list:)
    @words, @folded, @list = words, words.folded, list
    @references = references.index_by { it.places.first }
    @items, @places = [], Set.new
    place = 0
    place = [ except(place) || deny(place) || 0, place + 1 ].max while place < words.size
  end

  def people = items.flat_map(&:people)
  def include?(reference) = places.include?(reference.places.first)

  # Whether "meu" or "eu" is said of what is left out, or in doubt.
  def owner? = places.any? { OWNER.include?(@folded[it]) }

  private
    # Each answers the place to go on from, or nothing when the word there leaves nothing out.
    def except(place)
      from = place + 1
      return if ends?(from) || NOT_EXCEPTING_AFTER.include?(before(place))

      case @folded[place]
      when EXCEPTING then take(place, from)
      when EXCEPT then take(place, from) if starts?(place)
      when *EXCEPTING_OF then take(place, from) if OF.include?(@folded[from])
      when "sem"
        if EXCEPTING_WITHOUT.include?(@folded[from]) then take(place, from + 1)
        elsif Memory::Question::Subject::ARTICLES.include?(@folded[from]) then take(place, from)
        end
      end
    end

    def deny(place)
      from = place + 1
      return unless @folded[place].in?(%w[ nao nem ])
      return refuse(place) if ends?(from)

      being, was = BEING.include?(@folded[from]), @folded[from].in?(%w[ foi foram ficou ficaram ])
      from += 1 if being || was
      only = ONLY.include?(@folded[from])
      from += 1 if only || @folded[from] == "nem"
      return if ends?(from)

      if which?(from, bare: being || (!was && (before(place).in?(%w[ que e mas ]) || (starts?(place) && @folded[place] == "nao"))))
        only ? doubt(from - 1) : take(place, from, denied: before(place) != "que")
      elsif !(having?(from) || DONE.match?(@folded[from]))
        doubt(from)
      end
    end

    # "O gás não, …": what is said before it, from the last pause.
    def refuse(place)
      from = place
      from -= 1 until starts?(from)
      item, after = item(from)
      return unless after == place

      @items << item
      @places.merge(from..place)
      place + 1
    end

    # "Meu", "da Marina-demo", "com o Caio-demo"; `bare`, the name or the thing alone too: "que não é o gás", "mas não a Marina-demo".
    def which?(from, bare:)
      at = after_joining(from)
      return false if at >= @words.size

      if @references.key?(at) || @folded[at].in?(%w[ eu yo ]) then bare || (from...at).any? { !Memory::Question::Subject::ARTICLES.include?(@folded[it]) }
      elsif OWNER.include?(@folded[at]) then true
      else bare && at > from && thing?(at)
      end
    end

    # "Não tem nada da Marina-demo" has nothing of hers; "não tem a ver com ela", "nada com ela" and "não tem o gás" are of something else.
    def having?(place)
      HAVING.include?(@folded[place]) && !Memory::Question::Subject::ARTICLES.include?(@folded[place + 1]) &&
        !(@folded[place + 1] == "nada" && @folded[place + 2].in?(%w[ a com ]))
    end

    # Whoever is named from here to the pause, or to what is asked, and whatever a list is asked of.
    def doubt(place)
      until ends?(place) || ASKING.include?(@folded[place]) || state?(place)
        @places.merge(@references[place]&.places || [ place ]) if @references.key?(place) || OWNER.include?(@folded[place]) || (@list && thing?(place))
        place += 1
      end
      place
    end

    def take(place, from, denied: false)
      ending = place + 1
      loop do
        item, after = item(from, denied:)
        break if after.nil?

        @items << item unless item.none?
        ending = after
        from = and_then(after) or break
      end
      @places.merge(place...ending)
      ending
    end

    # What is taken from here, and the place after it: a person, the owner, or a thing with the words that go on from it.
    def item(place, denied: false)
      people, owner, things, last, at = [], false, [], nil, place

      while at < @words.size && (at == place || !@words.apart?(at))
        if @references.key?(at)
          people |= @references[at].people
          last = at = @references[at].places.last
        elsif OWNER.include?(@folded[at])
          owner = last = at
        elsif THAT.include?(@folded[at])
          last = at
        elsif thing?(at)
          break if last && things.last != at - 1 && !OF.include?(before(at))
          things << (last = at)
        elsif last ? !OF.include?(@folded[at]) : state?(at)
          break
        end
        at += 1
      end

      [ Item.new(people:, owner: owner.present?, things: things.map { Memory::Question::Subject.forms(@words[it]).to_set }, denied:), last && last + 1 ]
    end

    # Where the next of those left out begins: after "e" or "nem", or after the comma of a list that has one further on.
    def and_then(place)
      if place < @words.size && @words.apart?(place)
        place if names_one?(place) && (last = item(place).last) && last < @words.size && (@words.apart?(last) || and?(last))
      elsif and?(place) && names_one?(place + 1)
        place + 1
      end
    end

    def names_one?(place)
      at = after_joining(place)
      at < @words.size && (@references.key?(at) || OWNER.include?(@folded[at]) || (at > place && thing?(at)))
    end

    # "E" joins, "é" does not.
    def and?(place) = place < @words.size && AND.include?(@folded[place]) && !@words[place].match?(/é/i)

    def after_joining(place)
      place += 1 while place < @words.size && [ Memory::Question::Subject::ARTICLES, Memory::Question::Subject::JOINED, Memory::Question::Subject::BARE ].any? { it.include?(@folded[place]) }
      place
    end

    def before(place) = (@folded[place - 1] if place.positive?)
    def starts?(place) = place.zero? || @words.apart?(place)
    def ends?(place) = place >= @words.size || @words.apart?(place)
    def state?(place) = Memory::Question::State.word?(@folded[place])
    def thing?(place) = Memory::Question::Subject.thing?(@words, place) && !Memory::Question::Subject::WEAK.include?(@folded[place])
end

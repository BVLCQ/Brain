# What a question says of the thing it asks about (issue #368), read from how the question brings each word in and not from a list of
# the words there are: "quando vence a NF 42 do Caio-demo?" is about "nf" and "42", and "me passa o que está atrasado" about nothing.
#
# - Asked of one thing, a word brought in by an article or a preposition is of it ("o aluguel", "do forno"), with those that go on
#   from it ("o plano B"). With none brought in, each word is ("aluguel atrasado?").
# - Asked for a list, only what is named on purpose is: by a preposition ("na reforma"), or by "quais" or an article when Brain holds
#   something of that name ("quais contas"). A name nothing has, after an article ("o que a Fulana tem pendente?"), is somebody, as is
#   whoever it says has something, when it is told as a name ("me diz se a fulana tem algo atrasado"). Beside a person Brain knows ("da
#   Marina-demo e do contador"), a name nothing has takes nothing from theirs, and is `missing`.
# - What it leaves out (LeftOut) is not of it, nor is where he works (Workplace) when it asks for a list or names something more.
#
# A record is of the thing when its title has **every** one of those words, whatever its accents, its case and its plural. Any other
# word is `said` in passing: it draws the answer closer when a record has it ("o que falta pagar?"), and never empties it.
class Memory::Question::Subject
  # The words that say nothing of which thing, folded: they ask, they join, they are the state itself or any task or day.
  GENERIC = %w[
    a o as os um uma uns umas de da do das dos em no na nos nas num numa ao aos à e é ou que quê q com sem por pelo pela pelos pelas para pra pro pras pros
    ate sobre entre se ja so nao sim como onde quando qdo quanto quantos quanta quantas qual quais quem porque esta este estas estes essa esse essas
    esses isso isto aquilo aquele aquela aqueles aquelas ele ela eles elas dele dela deles delas eu mim me comigo nos voce voces vc meu meus minha
    minhas seu seus sua suas nosso nossos nossa nossas
    el la lo los las un una unos unas y en al del su sus mi mis yo es son esta estan hay sin cual cuales cuando cuanto cuantos cuantas quien quienes
    sao ser era eram sera serao foi foram estao estava estavam estou estamos fica ficam ficou vai vao vou vamos tem tenho temos ter tinha tiene tienen tengo tenemos ha houve existe
    existem deve devem devo devemos debe deben preciso precisa precisamos quero queria pode podem posso sabe saber falta faltam faltan mostra mostre mostrar
    diga diz dizer lista liste listar ver
    mais menos muito muita muitos muitas todo toda todos todas cada qualquer nem mas resto algo alguem alguma algumas algum alguns nada ninguem nenhum nenhuma outra outras outro outros
    ainda agora mesmo tambem ultimo ultima ultimos ultimas proximo proxima proximos proximas momento aqui la entao favor oi ola bom boa brain gente equipe time pessoal
    hoje ontem amanha hoy manana ayer dia dias semana semanas mes meses ano anos hora horas data datas fecha fechas final limite
    prazo prazos plazo plazos atraso atrasos atrasado atrasada atrasados atrasadas
    vence vencem vencen vencer vencera vencerao venceu venceram vencio vencieron vencia vencido vencida vencidos vencidas vencendo vencimento vencimentos vencimiento vencimientos
    pendente pendentes pendencia pendencias pendiente pendientes aberto aberta abertos abertas abierto abierta abiertos abiertas
    fechado fechada fechados fechadas concluido concluida concluidos concluidas cerrado cerrada cerrados cerradas bloqueado bloqueada bloqueados bloqueadas
    status andamento progresso progreso resumo situacao
    ta tao to cade pra pro ne ai oq oque vc vcs pq tb hj viu opa tipo cara la ca pf pfv desde antes depois atras tras contra quase logo cedo tempo vez
    dois duas tres quatro cinco seis sete oito nove dez primeiro primeira primeiros primeiras
    manha tarde noite feriado quinzena bimestre trimestre semestre fim final comeco inicio meio passado passada
    urgencia prioridade importancia ordem detalhe detalhes pressa calma lista agenda painel empresa
    entregam entregan entregas tarefa tarefas tarea tareas acao acoes item itens coisa coisas atividade atividades compromisso compromissos demanda demandas afazeres
  ].to_set { Folding.fold(it) }.freeze

  # The state said as a verb, in any of its forms: "atrasou", "deixei atrasar".
  STATE = /\A(?:atras|estour)\p{L}+\z|\Aperd(?:i|emos)\z/

  # What is done with a thing, and Brain's own names for its records, say which one only when nothing else does: "até quando tenho
  # para mandar o orçamento?" is about the budget, and "quando vence a entrega?" about a delivery Brain cannot tell.
  WEAK = %w[ entrega entregar mandar enviar fazer hacer terminar acabar concluir resolver fechar cuidar tratar ver
    projeto projetos meta metas objetivo objetivos entregavel entregaveis ].to_set.freeze

  # How a word is brought in: by a preposition, alone or joined to its article; by an article, which a preposition may come before; or
  # by a word that asks which. Between them and it there may be whose it is, or its place in a row.
  JOINED = %w[ do da dos das no na nos nas ao aos pelo pela pelos pelas pro pros pras num numa del al deste desta nesse nessa neste nesta desse dessa ].to_set.freeze
  BARE = %w[ de sobre com sem para pra em por ate contra con sin ].to_set.freeze
  ARTICLES = %w[ o a os as um uma uns umas el los las un una esse essa este esta aquele aquela esses essas estes estas ].to_set.freeze
  WHICH = %w[ qual quais algum alguma alguns algumas nenhum nenhuma cada tem ha cual cuales ].to_set.freeze
  BETWEEN = %w[ meu minha meus minhas seu sua seus suas nosso nossa nossos nossas proximo proxima proximos proximas ultimo ultima ultimos ultimas
    primeiro primeira outro outra mesmo mesma tal mi mis su sus ].to_set.freeze
  # "tem algo de urgente", "o que tem de novo": no thing named on purpose.
  SOME = %w[ algo coisa coisas que tem tudo nada mais nadie ].to_set.freeze

  HAVING = %w[ tem tinha deve devem precisa precisam ].to_set.freeze
  # "Sexta tem algo vencendo?", "o sistema tem algo atrasado?": nobody.
  NOBODY = %w[ sistema segunda terca quarta quinta sexta sabado domingo segunda-feira terca-feira quarta-feira quinta-feira sexta-feira
    janeiro fevereiro marco abril maio junho julho agosto setembro outubro novembro dezembro ].to_set.freeze

  # A name in capitals spelled as a small word ("o DAS", "a OS 42", "o IR"), with the words before it that no small word takes.
  NAMED_AS_WORDS = { "das" => %w[ o do no ao um ], "ir" => %w[ o do no ao um ], "os" => %w[ a da na uma ] }.freeze

  # The days, and the forms that only ask, that are more than one word: a "segunda" that is no day ("a segunda parcela") stays.
  UNTIL = '(?:n[ao]s?|em|nest[ea]|ness[ea]|est[ea]|ess[ea]|at[ée]|pr[ao]|para|de|vence[mn]?|pr[óo]xim[ao])\s+'
  MONTHS = "janeiro|fevereiro|mar[çc]o|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro"
  ASIDE = Regexp.union(
    /\b#{UNTIL}(?:#{UNTIL}|o\s+|a\s+)?(?:segunda|ter[çc]a|quarta|quinta|sexta|s[áa]bado|domingo)(?:[-\s]feira)?(?=\s*(?:[?!.,;]|\z))/i,
    /\b(?:em|at[ée]|neste|nesse|este|para|pra|no\s+m[êe]s\s+de)\s+(?:#{MONTHS})(?:\s+de\s+\d{4})?\b/i,
    /\b(?:dia\s+)\d{1,2}(?:\/\d{1,4}){0,2}\b|\b\d{1,2}\/\d{1,2}(?:\/\d{2,4})?\b/i,
    /\b\d+\s+(?=(?:pr[óo]xim|dias?|semanas?|m[êe]s|meses|horas?|tarefas?|itens|coisas|pend[êe]ncias|prazos)\b|pr[óo]xim)/i,
    /\b(?:come[çc]o|in[íi]cio|fim)\s+d[eao]\s+(?:dia|semana|m[êe]s|ano)\b/i,
    /\bfalta[mn]?\s+(?:fazer|hacer)\b/i,
    /\b(?:fica|queda)[mn]?\s+(?:pront|list)[oa]s?\b/i,
    /\b(?:antes|depois)\s+d[eoa]s?\s+\p{L}+|\bat[ée]\s+[oa]\s+\p{L}+/i,
    /\b(?:da|do|por)\s+(?:lado|parte)\s+(?=d[aeo]s?\s)/i,
    /\bvoc[êe]s?\s+(?:me\s+)?(?:sabe|pode|consegue|poderia|saberia)\w*(?:\s+me)?(?:\s+(?:dizer|falar|mostrar|ver))?\b/i)

  # "Deixa o gás de lado": without it.
  PUT_ASIDE = /\bdeix[ae]\s+(.{1,60}?)\s+de\s+(?:lado|fora)\b/i

  # "Na minha mão", "da minha parte": with the owner.
  WITH_HIM = /\b(?:da|de|por|na|no|em)\s+(?:minhas?|meu)\s+(?:parte|nome|m[ãa]os?|mesa)\b/i

  class << self
    # The words one may be the plural of, or the act of ("pagamento" is of "pagar"), itself among them: two words are the same thing
    # when they share one.
    def forms(word)
      folded = Folding.fold(word)
      return [ folded.delete_suffix("s") ] if word.match?(/\A\p{Lu}{2,}s\z/)
      return [ folded, *acts(folded) ] if folded.size < 4 || !folded.end_with?("s")

      [ folded, folded.delete_suffix("s"), *{ /[oa]es\z/ => "ao", /ais\z/ => "al", /eis\z/ => "el", /ois\z/ => "ol", /ens\z/ => "em", /(?<=[rzsl])es\z/ => "" }
        .filter_map { |plural, singular| folded.sub(plural, singular) if folded.match?(plural) } ].then { |all| all | all.flat_map { acts(it) } }
    end

    # Whether the word there may be a thing: no small word, and none of state.
    def thing?(words, place)
      folded = words.folded[place]
      words.name_in_capitals?(place) || !(GENERIC.include?(folded) || STATE.match?(folded) || NAMED_AS_WORDS.key?(folded))
    end

    # The folded words of a title and what they are forms of, without its small words.
    def title_forms(title)
      words = Memory::Question::Words.new(title)
      words.each_index.reject { !words.name_in_capitals?(it) && NAMED_AS_WORDS.key?(words.folded[it]) }.flat_map { forms(words[it]) }.to_set
    end

    private
      # "Pagamento" and "assinatura" are of the verb, and so is "compra" of "comprar".
      def acts(folded)
        stem = folded[/\A(\p{L}{2,})[aei](?:mento|cao|tura)\z/, 1]
        [ *(%w[ ar er ir ].map { stem + it } if stem), *("#{folded}r" if folded.match?(/\A\p{L}{5,}a\z/)) ]
      end
  end

  # `words` are the question's (Words); `named` the places of those that name its people; `held` what Brain's titles say; `list`
  # whether it asks for one; `left_out` the places of what it leaves out.
  def initialize(words, named:, held:, list:, left_out: [])
    @words, @named, @held, @list, @left_out = words, named.to_set, held, list, left_out.to_set
    weak, strong = words.each_index.select { says?(it) }.partition { WEAK.include?(words.folded[it]) }
    working, strong = strong.partition { workplaces.include?(it) }
    @workplace = list ? working : []
    strong = working if strong.empty? && !list
    about = strong.select { on_purpose?(it) }
    about = strong if about.empty? && !list && named.empty?
    about = weak if strong.empty? && !list && named.empty?
    @about, @said = [ about, (list ? strong : strong | working) - about ].map { |places| places.map { forms_of(it) } }
  end

  # The places of the words that only say where he works.
  attr_reader :workplace

  def empty? = @about.empty?
  def said_any? = @said.any?

  # What it asks about beside a person Brain knows and Brain holds nothing of, as it was written: "do contador", in "da Marina-demo e do contador".
  def missing = beside.map { |places| places.map { @words[it] }.join(" ") }

  def in?(title) = @about.all? { @held.forms_in(title).intersect?(it) }
  def mostly_in?(title) = @about.count { @held.forms_in(title).intersect?(it) } * 2 > @about.size

  # Of these records, those that also have the words said in passing, each counted only when one of them has it. None when none does.
  def closest(records)
    return if @said.empty?

    has = records.reduce(Set.new) { |all, record| all.merge(@held.forms_in(record.title)) }
    @said.uniq.select { has.intersect?(it) }.presence&.reduce(records) do |left, forms|
      left.select { @held.forms_in(it.title).intersect?(forms) }.presence || left
    end
  end

  private
    def says?(place)
      !@named.include?(place) && !@left_out.include?(place) && self.class.thing?(@words, place)
    end

    def on_purpose?(place)
      return false if beside.any? { it.include?(place) }

      case brought_by(place)
      when :preposition, :having then true
      when :article then !@list || (@words.capital?(place) && @named.empty?) || @held.include?(@words[place])
      when :which then !@list || @held.include?(@words[place])
      end
    end

    # The places of a word or a name for where he works, brought in as a place or as who has something, with nothing going on from
    # it: "na padaria", "a loja", and not "na loja do centro" or "a loja nova".
    def workplaces
      @workplaces ||= @words.each_index.each_with_object(Set.new) do |place, places|
        next if places.include?(place) || !says?(place) || !brought_by(place).in?(%i[ preposition article having ])

        ending = place
        while (further = work.ending(ending) || (work.ending(ending + 1) if of?(ending)))
          ending = further
        end
        places.merge(place...ending) if ending > place && !goes_on?(ending)
      end
    end

    def work = @work ||= Memory::Question::Workplace.new(@words, held: @held)

    def of?(place) = Memory::Question::LeftOut::OF.include?(@words.folded[place])

    def goes_on?(place)
      following = of?(place) ? place + 1 : place
      place < @words.size && !@words.apart?(place) && following < @words.size && says?(following)
    end

    # A word that goes on from one brought in ("a farinha integral", "NF 42") is brought in with it; after a person's name, only when
    # written as more of that name. "Está" is no "esta".
    def brought_by(place, word = place)
      (@brought ||= {}).fetch([ place, word ]) { |known| @brought[known] = bringing(place, word) }
    end

    def bringing(place, word)
      before = place - 1
      return :having if having.include?(place)
      return if place.zero? || @words.apart?(place)
      return (:preposition if @words.capital?(word)) if @named.include?(before)
      return brought_by(before) if says?(before)

      case joining = @words.folded[before]
      when JOINED then infinitive?(word) && joining == "pro" ? nil : :preposition
      when ARTICLES
        if (joining == "a" && infinitive?(word)) || @words[before].match?(/á\z/i) then nil
        else before.positive? && !@words.apart?(before) && BARE.include?(@words.folded[before - 1]) ? :preposition : :article
        end
      when WHICH then :which
      when BETWEEN then brought_by(before, word) || :article
      when BARE then :preposition unless joining.in?(%w[ em por ]) || infinitive?(word) || (joining == "de" && before.positive? && SOME.include?(@words.folded[before - 1]))
      end
    end

    # The places of whoever it says has something: "o que a fulana tem pendente?", "me diz se a Fulana tem…", "contador tem…", when Brain has it.
    def having
      @having ||= @words.each_index.each_with_object(Set.new) do |verb, places|
        next if !@list || !HAVING.include?(@words.folded[verb])

        from = verb
        from -= 1 while from.positive? && !@words.apart?(from) && says?(from - 1)
        places.merge(from...verb) if from < verb && told_as_a_name?(from...verb)
      end
    end

    # With no article a word there may be anything ("afinal tem algo atrasado?"), so only what is written as a name is one.
    def told_as_a_name?(places)
      return false if places.any? { NOBODY.include?(@words.folded[it]) }

      before = @words.folded[places.first - 1] unless places.first.zero? || @words.apart?(places.first)
      ARTICLES.include?(before) || places.any? { @words.capital?(it) || @words[it].include?("-") || (before.in?([ nil, "se" ]) && @held.include?(@words[it])) }
    end

    # The places, for each, of somebody else said beside a person Brain knows and of whom it holds nothing: "da Marina-demo e do contador", "do
    # contador e da Marina-demo".
    def beside
      @beside ||= !@list || @named.empty? ? [] : @words.each_index.filter_map do |place|
        next unless says?(place) && brought_in_by?(place - 1) && !@held.include?(@words[place])

        ending = place + 1
        ending += 1 while ending < @words.size && !@words.apart?(ending) && says?(ending)
        place...ending if beside_somebody?(place - 1, ending)
      end
    end

    # From the word that brings it in to the word after it.
    def beside_somebody?(from, ending)
      (joined_by_and?(from - 1) && @named.include?(from - 2)) ||
        (joined_by_and?(ending) && @words.folded[ending + 1]&.first == @words.folded[from].first && brought_in_by?(ending + 1) && @named.include?(ending + 2))
    end

    def brought_in_by?(place) = place.positive? && [ JOINED, BARE, ARTICLES ].any? { it.include?(@words.folded[place]) }
    def joined_by_and?(place) = place.positive? && place < @words.size && @words.folded[place] == "e" && @words[place].match?(/\Ae\z/i) && !@words.apart?(place) && !@words.apart?(place + 1)

    # "para resolver", "a pagar": what is to be done, and no thing.
    def infinitive?(place) = @words.folded[place].match?(/\A\p{L}{2,}[aei]r\z/)

    def forms_of(place) = self.class.forms(@words[place]).to_set
end

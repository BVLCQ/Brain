# What a question asks of the state of the records, read from its words of state and time, folded (Memory::Question): what is late,
# when something is due, what is done, or how the open ones are.
#
# A "não" changes that only as the closed lists here say (issue #421): right before a word of state, in a list, it asks for the others ("quais
# tarefas não estão atrasadas?"). One they know to be about the answer, and not how, makes the question `unsure`. Any other "não" is of
# another sentence, and denies nothing.
class Memory::Question::State
  # The words of state and time, in Portuguese and Spanish, without accents, as they are looked for: the question is a sum over the
  # records, not a text.
  WORDS = Regexp.new("\\b(?:" + [
    "atras\\p{L}+", "estour(?:ad[oa]s?|ou|aram)", "prazo\\p{Word}*", "venc\\p{Word}*", "pendente\\p{Word}*", "pendencias?", "quem deve", "deve ao? mim",
    "bloquead\\p{Word}*", "status", "quando (?:vence|entrega|fica pronto)", "que faltam?", "falta fazer", "tem (?:para|pra) (?:entregar|fazer|terminar|resolver)", "em aberto", "abertas?",
    "fechad\\p{Word}*", "concluid\\p{Word}*", "progresso", "andamento",
    "vencid\\p{Word}*", "plazo\\p{Word}*", "pendiente\\p{Word}*", "abiert\\p{Word}*", "cerrad\\p{Word}*", "progreso"
  ].join("|") + ")\\b", Regexp::IGNORECASE)

  # The question asks when something is due, in any order of its words ("quando vence…", "… vence quando?", "vence amanhã?",
  # "qual o prazo de…", "até quando…", "quando o Caio-demo entrega…"), in Portuguese and Spanish, and not what is late already.
  DUE = /\b(?:vence(?:[mnr]|ra|rao|ndo)?|vencimi?entos?|prazos?|plazos?|(?:ate|hasta)\s+[qc]uando|data\s+(?:de\s+entrega|limite|final)|qual\s+(?:e\s+)?a\s+data)\b/
  WHEN = /\b(?:quando|qdo|cuando|que\s+(?:dia|data|fecha))\b/
  DELIVERED = /\b(?:entrega[mnr]?|(?:fica|queda)[mn]?\s+(?:pront|list)[oa]s?)\b/
  LATE = /\b(?:atras\p{L}+|estour(?:ad[oa]s?|ou|aram)|vencid[oa]s?|venceu|venceram|vencio|vencieron|perdi|perdemos|pass\p{Word}+\s+do\s+prazo)\b/
  DONE = /\b(?:fechad|concluid|cerrad)[oa]s?\b/
  OPEN = /\A(?:pendent|pendenc|pendient|abert|abiert)/

  BEING = "(?:esta[on]?|estao|estavam?|estejam?|tao?|e|sao|ficou|ficaram|foi|foram|sejam?|eram?|tem|tinham?|ha)"
  # "Fora do prazo", but not of what was delivered so; "não está no prazo", "não entregou no prazo".
  PAST_DUE = /(?<!entregou |entregaram |entreguei |terminou |fez |fiz )\bfora\s+do\s+prazo\b/
  DONE_BY = "(?:(?:entreg|mand|envi|termin|acab|fech|pag)(?:ou|aram|ei|uei|amos)|(?:conclu|resolv)(?:[ei]u|[ei]ram|i)|fez|fizeram|fiz|(?:foi|foram|ficou|ficaram)\\s+(?:entregues?|feit[oa]s?|pag[oa]s?|pront[oa]s?|concluid[oa]s?|terminad[oa]s?))"
  IN_TIME = "(?:no|dentro\\s+do)\\s+prazo\\b(?!\\s+d[aeo]s?\\b)"
  NOT_IN_TIME = /\bnao\s+(?:#{BEING}\s+(?:mais\s+|ainda\s+)?|#{DONE_BY}\s+(?:nada\s+|tudo\s+)?)#{IN_TIME}/
  # "O que está no prazo", "tarefas no prazo".
  ON_TIME = /\b(?:(?<being>esta[on]?|estao|tao?)|tarefas?|coisas?|itens)\s+(?:ainda\s+)?#{IN_TIME}/

  # A "não" and the state it denies: "não estão atrasadas", "ainda não venceu", "nem pendente", "sem prazo". "Não está tão atrasado" denies no lateness.
  DENIED = /\b(?<no>nao|nem|sem|no(?=\s+estan?\b))\s+(?<being>#{BEING}\s+)?(?:(?:mais|ainda|ja|nem|em)\s+)?(?<state>(?:fora|pass(?:ou|aram|ad[oa]s?|a|am))\s+do\s+prazo|\p{L}+)/
  # What a list is asked with. Without it, "as tarefas não estão atrasadas?" asks whether they are.
  WHICH = /\b(?:que|oq|quais|qual|quem|quant[oa]s|alg(?:o|um|uma|uns|umas)|tudo|cuales|quien(?:es)?)\b/
  WHICH_ONES = /\A\W*(?:qual|quant[oa]s|so\s+[oa]s?\s+que)\b/
  WHOM = /\b(?:quem|quien(?:es)?)\b/
  WHOM_HAVING = /\b(?:quem|quien(?:es)?)\s+(?:\p{L}+\s+)?(?:nao\s+tem|sem)\s+(?:nenhuma?\s+)?(?:tarefas?|coisas?|pendencias?|itens|nada)\s+(?:atras|vencid|estour|pendent|abert)/
  SAID_OF = /(?:d[oa]s?|t[oa]s?|entes?)\z/
  THINGS = /\b(?:tarefas?|coisas?|itens|pendencias?|contas?)\s*\z/
  # "Não me mostre o que não está atrasado", "tirando o que não está pendente": he refuses the ones the "não" asks for.
  REFUSED = /\b(?:nao\s+(?:me\s+)?(?:quero|queria|preciso|fal[ae]|mostr[ae]|traga|traz|diga|liste|interessam?)|poupe|tirando|exceto|excepto|(?<!pelo |ao |ou )menos|salvo|fora|ignorando|(?<!nao |nao me )(?:ignor|esquec|pul)[ae]|sem\s+(?:contar|as?|os?|incluir))\b/

  # What somebody has to do, or has not done: a state only when it says of whom, since "o que precisa fazer para…" asks how.
  DOING = "(?:entregar|mandar|enviar|fazer|terminar|acabar|concluir|resolver|fechar)"
  OWED = /\b(?:(?:tem|tenho|temos)\s+(?:que|de)|precis(?:am?|o|amos)|devem?|devo)\s+(?:de\s+)?(?:me\s+)?#{DOING}\b/
  NOT_OWED = /\b(?:o\s?que|oq|quais|quem)\b[^,;.!?]{0,80}\bnao\s+#{OWED}/
  UNDONE = /\bnao\s+(?:me\s+)?(?:(?:entreg|mand|envi|termin|acab|fech)(?:ou|aram|ei|amos)|(?:conclu|resolv)(?:[ei]u|[ei]ram|i)|fez|fizeram|fiz)\b/
  TO_DO = Regexp.union(OWED, UNDONE)
  TO_DO_LAST = /#{TO_DO}(?:\s+(?:ainda|hoje|amanha|n?es[st]a\s+semana))?\W*\z/
  # "O que tenho que mandar pra Marina-demo", "o que não mandei pra Marina-demo": his to do, and not theirs.
  BY_HIM = /\b(?:tenho|temos|preciso|precisamos|devo|devemos|fiz|fizemos|\p{L}+(?:ei|amos)|(?:conclu|resolv)i)\b/

  # A word of state, of a date or of being late.
  def self.word?(folded) = [ WORDS, LATE, DUE, DONE ].any? { it.match?(folded) }

  def initialize(folded, list: false)
    @folded, @denied = folded, []
    @list = list || WHICH_ONES.match?(folded)
    @asked = @list ? folded.gsub(DENIED) { |said| denial?($~) ? deny($~) : said } : folded
    read_in_time if @list
  end

  def any? = WORDS.match?(@folded) || due?

  # Something somebody has to do, or has not done, whoever it is.
  def to_do? = TO_DO.match?(@folded)
  def not_owed? = NOT_OWED.match?(@folded)
  def by_him? = @folded[TO_DO]&.match?(BY_HIM)
  def to_do_last? = TO_DO_LAST.match?(@folded)

  def late? = [ LATE, PAST_DUE, NOT_IN_TIME ].any? { it.match?(@asked) }
  def due? = !late? && (DUE.match?(@asked) || (WHEN.match?(@asked) && DELIVERED.match?(@asked)))
  def done? = DONE.match?(@asked) || denies?(OPEN)
  def on_time? = !late? && (denies_lateness? || @in_time)

  # It denies what Brain cannot tell the records without: a date ("o que não vence hoje?"), what is owed, one state beside another it is at
  # odds with, the very ones he refuses, or who is late, since who has something on time may have something late. What is asked to be late
  # is late whatever else is denied.
  def unsure?
    WHOM_HAVING.match?(@folded) || !late? && (@whom || @refused || not_owed? || @denied.any? { |state| !(lateness?(state) || [ OPEN, DONE ].any? { it.match?(state) }) } ||
      (denies?(OPEN) && due?) || (denies_lateness? && DONE.match?(@asked)))
  end

  private
    # "O que está no prazo?" and "tarefas no prazo", and not "o aluguel está no prazo?".
    def read_in_time
      said = ON_TIME.match(@asked) or return
      before = clause_before(said)
      @in_time = said[:being].nil? || WHICH.match?(before)
      @refused ||= @in_time && REFUSED.match?(before)
    end

    def denies?(state) = @denied.any? { state.match?(it) }
    def denies_lateness? = @denied.any? { lateness?(it) }
    def lateness?(state) = LATE.match?(state) || PAST_DUE.match?(state)

    def denial?(said)
      return false unless self.class.word?(said[:state])

      before = clause_before(said)
      WHICH.match?(before) || (said[:being].nil? && (said[:no] == "sem" ? THINGS.match?(before) : SAID_OF.match?(said[:state])))
    end

    def deny(said)
      before = clause_before(said)
      @whom ||= WHOM.match?(before)
      @refused ||= REFUSED.match?(before)
      @denied << said[:state]
      " "
    end

    def clause_before(said) = said.pre_match.split(/[,;.!?]/, -1).last.to_s
end

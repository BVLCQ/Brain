# What a question asks of the state of the records, read from its words of state and time, folded (Memory::Question): what is late,
# when something is due, what is done, or how the open ones are. A "não" right before a word of state denies it (issue #421): "quais tarefas
# não estão atrasadas?" asks for the others.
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
  LATE = /\b(?:atras\p{L}+|estour(?:ad[oa]s?|ou|aram)|vencid[oa]s?|venceu|venceram|vencio|vencieron|perdi|perdemos|(?:pass\p{Word}+|fora)\s+do\s+prazo|nao\s+\p{L}+(?:\s+(?!(?:que|quais|quem|oq|se)\b)[\p{L}-]+){0,4}\s+(?:no|dentro\s+do)\s+prazo)\b/
  DONE = /\b(?:fechad|concluid|cerrad)[oa]s?\b/
  OPEN = /\A(?:pendent|pendenc|pendient|abert|abiert)/

  # A "não" and the word it denies: "não estão atrasadas", "ainda não venceu", "nem pendente", "sem prazo". "Não está tão atrasado" denies no lateness.
  DENIED = /\b(?:nao|nem|sem|no(?=\s+estan?\b))\s+(?<being>(?:esta[on]?|estao|estavam?|estejam?|tao?|e|sao|ficou|ficaram|foi|foram|sejam?|eram?|tem|tinham?|ha)\s+)?(?:(?:mais|ainda|ja|nem|em)\s+)?(?<state>\p{L}+)/
  # What a list is asked with. Without it, "as tarefas não estão atrasadas?" asks whether they are.
  WHICH = /\b(?:que|oq|quais|qual|quem|alg(?:o|um|uma|uns|umas)|tudo|cuales|quien(?:es)?)\b/
  WHOM = /\b(?:quem|quien(?:es)?)\b/
  ATTRIBUTE = /(?:d[oa]s?|t[oa]s?|entes?)\z/

  # What somebody has to do, or has not done: a state only when it says of whom, since "o que precisa fazer para…" asks how.
  DOING = "(?:entregar|mandar|enviar|fazer|terminar|acabar|concluir|resolver|fechar)"
  OWED = /\b(?:(?:tem|tenho|temos)\s+(?:que|de)|precis(?:am?|o|amos)|devem?|devo)\s+(?:de\s+)?(?:me\s+)?#{DOING}\b/
  UNDONE = /\bnao\s+(?:me\s+)?(?:(?:entreg|mand|envi|termin|acab|fech)(?:ou|aram|ei|amos)|(?:conclu|resolv)(?:[ei]u|[ei]ram|i)|fez|fizeram|fiz)\b/
  TO_DO = Regexp.union(OWED, UNDONE)
  TO_DO_LAST = /#{TO_DO}(?:\s+(?:ainda|hoje|amanha|n?es[st]a\s+semana))?\W*\z/

  # A word of state, of a date or of being late.
  def self.word?(folded) = [ WORDS, LATE, DUE, DONE ].any? { it.match?(folded) }

  def initialize(folded, list: false)
    @folded, @denied = folded, []
    @asked = list ? folded.gsub(DENIED) { |said| denial?($~) ? deny($~) : said } : folded
  end

  def any? = WORDS.match?(@folded) || due?

  # Something somebody has to do, or has not done, whoever it is.
  def to_do? = TO_DO.match?(@folded)
  def to_do_last? = TO_DO_LAST.match?(@folded)

  def late? = LATE.match?(@asked)
  def due? = !late? && (DUE.match?(@asked) || (WHEN.match?(@asked) && DELIVERED.match?(@asked)))
  def done? = DONE.match?(@asked) || denies?(OPEN)
  def on_time? = !late? && denies?(LATE)

  # It denies what Brain cannot tell the records without: a date ("o que não vence hoje?"), one state beside another it is at odds
  # with, or who is late, since who has something on time may have something late.
  def unsure?
    @denied.any? { |word| [ LATE, OPEN, DONE ].none? { it.match?(word) } } || @whom ||
      (denies?(OPEN) && (late? || due?)) || (denies?(LATE) && DONE.match?(@asked))
  end

  private
    def denies?(state) = @denied.any? { state.match?(it) }

    def denial?(said)
      self.class.word?(said[:state]) && (WHICH.match?(clause_before(said)) || (said[:being].nil? && ATTRIBUTE.match?(said[:state])))
    end

    def deny(said)
      @whom ||= WHOM.match?(clause_before(said))
      @denied << said[:state]
      " "
    end

    def clause_before(said) = said.pre_match.split(/[,;.!?]/, -1).last.to_s
end

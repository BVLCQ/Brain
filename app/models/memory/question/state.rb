# What a question asks of the state of the records, read from its words of state and time, folded (Memory::Question): what is late,
# when something is due, what is done, or how the open ones are.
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

  # A word of state, of a date or of being late.
  def self.word?(folded) = [ WORDS, LATE, DUE, DONE ].any? { it.match?(folded) }

  def initialize(folded)
    @folded = folded
  end

  def any? = WORDS.match?(@folded) || due?

  def late? = LATE.match?(@folded)
  def due? = !late? && (DUE.match?(@folded) || (WHEN.match?(@folded) && DELIVERED.match?(@folded)))
  def done? = DONE.match?(@folded)
end

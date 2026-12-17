# A question's card (the owner's pick L of `pergunta`): each answer has its letter, as the pick draws it ("A ou B
# responde · C escreve abaixo"), and the first letters are its keys.
module QuestionsHelper
  # The letters that are keys: no more than a card shows at a glance, and none of the page's other keys (x Descartar,
  # u Desfazer a resposta) nor the lists' (j, k).
  OPTION_KEYS = %w[ a b c d e f g h ].freeze

  # The letter an answer shows: A, B, C… and, past Z, its number.
  def question_option_letter(index)
    index < 26 ? ("A".ord + index).chr : (index + 1).to_s
  end

  # The key that presses it, or none past the eighth: those answers stay a click and a Tab away.
  def question_option_key(index)
    OPTION_KEYS[index]
  end
end

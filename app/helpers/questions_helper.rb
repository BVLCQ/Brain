# A question's card (the owner's pick L of `pergunta`): each answer has its letter, as the pick draws it ("A ou B
# responde · C escreve abaixo"), and the first letters are its keys.
module QuestionsHelper
  # The letters that are keys: no more than a card shows at a glance, and none of the page's other keys (x Descartar,
  # u Desfazer a resposta) nor the lists' (j, k).
  OPTION_KEYS = %w[ a b c d e f g h ].freeze

  # The letter an answer shows: A, B, C… and, past Z, its number. None while the keys of one letter are off.
  def question_option_letter(index)
    return unless letter_keys?

    index < 26 ? ("A".ord + index).chr : (index + 1).to_s
  end

  # The key that presses it, or none past the eighth: those answers stay a click and a Tab away.
  def question_option_key(index)
    OPTION_KEYS[index]
  end

  # What the fold under the owner's answer says (the pick L of `pergunta`): the agent applied it; or, before that, it kept
  # the answer for its next round, or it resumed the session and is applying now.
  def question_applied_label(question, resumed:)
    if question.status == "aplicada"
      resumed ? t("questions.show.resumed_applied") : t("questions.show.applied")
    elsif resumed
      t("questions.show.resumed")
    else
      t("questions.show.answered")
    end
  end
end

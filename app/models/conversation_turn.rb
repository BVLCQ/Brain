# One turn of a conversation with Brain (P-08): the question and the answer routed recall gave, part by part with its
# leg, label and source code (Memory::Recall#as_json), or the memory server's reflection on it (P5-07b: `kind`
# "reflection", with its label, text and state), and who asked. Written only by Conversation, whose events carry none of
# its text.
class ConversationTurn < ApplicationRecord
  REFLECTION = "reflection"

  belongs_to :conversation, inverse_of: :turns

  validates :question, presence: true, length: { maximum: Memory::QUESTION_MAX }
  validates :position, numericality: { only_integer: true, greater_than: 0 }
  validates :actor_kind, inclusion: { in: Current::ACTOR_KINDS }

  def reflection?
    answer["kind"] == REFLECTION
  end

  def reflection_state
    answer["state"] if reflection?
  end

  # The memory server's text, nil when it answered nothing (an empty answer, or a server that did not answer).
  def reflection_text
    answer["text"] if reflection?
  end

  # A recall with no part, or a reflection that did not answer. What it says is `no_answer`'s, or the reflection's state's.
  def none?
    reflection? ? reflection_state != "answered" : parts.empty?
  end

  # What a recall with no part says (Memory::Recall.no_answer): a leg could not be asked, say, which is no "Não consta".
  def no_answer = Memory::Recall.no_answer(answer.fetch("legs", {}))

  # What the JSON face's summary says of this answer (spec/03): a recall's parts, or a reflection's state, each in the
  # words the panel shows with it.
  def summary
    if reflection?
      I18n.t("memory.reflection.#{reflection_state == "answered" ? "summary" : reflection_state}")
    elsif none?
      I18n.t("memory.recall.#{no_answer}")
    else
      Memory::Recall.summary(parts, missing)
    end
  end

  def parts
    Array(answer["parts"])
  end

  # Whom or what the question asked about beside somebody Brain knows, and no record is of (Memory::Recall#missing).
  def missing = Array(answer["missing"])

  def parts_of(leg)
    parts.select { it["leg"] == leg }
  end

  def leg_state(leg)
    answer.dig("legs", leg)
  end

  # The name of the agent or the unattended run that asked it (P-15), nil when the owner did.
  def agent_mark
    actor_name.presence || I18n.t("conversations.agent") if presence.in?(%w[ agent unattended ])
  end
end

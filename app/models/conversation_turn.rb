# One turn of a conversation with Brain (P-08): the question and the answer routed recall gave, part by part with its
# leg, label and source code (Memory::Recall#as_json), and who asked. Written only by Conversation, whose events carry
# none of its text.
class ConversationTurn < ApplicationRecord
  belongs_to :conversation, inverse_of: :turns

  validates :question, presence: true, length: { maximum: Memory::QUESTION_MAX }
  validates :position, numericality: { only_integer: true, greater_than: 0 }
  validates :actor_kind, inclusion: { in: Current::ACTOR_KINDS }

  def parts
    Array(answer["parts"])
  end

  def parts_of(leg)
    parts.select { it["leg"] == leg }
  end

  def leg_state(leg)
    answer.dig("legs", leg)
  end

  def none?
    parts.empty?
  end

  # The name of the agent or the unattended run that asked it (P-15), nil when the owner did.
  def agent_mark
    actor_name.presence || I18n.t("conversations.agent") if presence.in?(%w[ agent unattended ])
  end
end

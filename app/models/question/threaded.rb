# The question's dialog thread (D-09): either side replies while the question is open or answered, so the agent can
# ask for more context and the owner can answer back. The owner's voice, in person or relayed, signs as the owner;
# anyone else, Auto-sync included, signs as the agent. Replying is not answering, so Auto-sync may reply. A message is
# never edited or removed: the thread is the conversation as it happened.
module Question::Threaded
  extend ActiveSupport::Concern

  included do
    acts :replied, as: :fact, irreversible: "the thread is the conversation as it happened"

    has_many :messages, -> { order(:id) }, class_name: "QuestionMessage", dependent: :destroy, inverse_of: :question
  end

  def reply(body, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:replied, :body_required, field: :body) if body.blank?
    refuse_to(:replied, :thread_closed, status:) unless status.in?(%w[ aberta respondida ])

    transaction do
      messages.create!(author: Current.owner_voice? ? "owner" : "agent", body:).tap do |message|
        track_event :replied, particulars: { author: message.author, body: }, prov:, source:, occurred_on:
      end
    end
  end
end

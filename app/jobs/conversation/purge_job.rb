# Purges a deleted conversation once its Desfazer ran out (P-14), and any other whose time has come. It carries the
# conversation's id only, never its text. Purging is the system's own step.
class Conversation::PurgeJob < ApplicationJob
  queue_as :default

  discard_on ActiveJob::DeserializationError

  def perform(conversation)
    Current.set(presence: "system") do
      conversation.purge_now
      Conversation.purge_expired
    end
  end
end

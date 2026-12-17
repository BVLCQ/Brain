json.data do
  json.id @conversation.id
  json.discarded_at @conversation.discarded_at.iso8601
end
json.summary t("conversations.destroy.summary", seconds: Conversation::UNDO_WINDOW.to_i)

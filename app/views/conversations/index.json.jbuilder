json.data do
  json.conversations @conversations do |conversation|
    json.partial! "conversations/conversation", conversation: conversation
    json.questions conversation.turns_count
  end
end
json.summary t("conversations.index.summary", count: @conversations.size)

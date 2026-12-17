json.data do
  json.conversation { json.partial! "conversations/conversation", conversation: @conversation }
  json.turn do
    json.position @turn.position
    json.answer @turn.answer
  end
end
json.summary @turn.none? ? t("memory.recall.none") : t("memory.recall.summary", count: @turn.parts.size)

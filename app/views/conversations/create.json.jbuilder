json.data do
  json.conversation { json.partial! "conversations/conversation", conversation: @conversation }
  json.turn do
    json.position @turn.position
    json.answer @turn.answer
  end
end
json.summary @turn.summary

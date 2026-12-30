json.data do
  json.kinds @queue.kinds
  json.counts @queue.counts
  json.total @queue.total
  # The kinds an extension could not answer: their items are in no count, and nobody knows how many wait.
  json.unread @queue.unread.map(&:key)
  json.items @items do |item|
    plan = item.plan&.lines
    json.kind item.kind
    json.code item.code
    json.title item.title.to_s(whole_in: "whole")
    json.why item.why&.to_s(whole_in: "whole")
    json.effect item.door ? item.payload : item.effect&.to_s(whole_in: "whole")
    json.notes item.notes.map { it.to_s(whole_in: "whole") }
    # Every line the gate would show him of what his yes does; an agent that relays it shows him all of them first.
    json.plan plan&.map { it.to_s(whole_in: "whole") }
    # Each value too long for a line above, whole.
    json.whole [ item.title, item.why, (item.effect unless item.door), *plan ].compact.flat_map(&:whole).uniq
    json.prov item.prov
    json.source item.source
    json.occurred_on item.occurred_on&.iso8601
    json.batch_acceptable item.batch_acceptable
    json.door item.door
    json.gate item.gate
  end
  # The owner answered these; the agent applies each before anything else and records how (brain_review.applied).
  json.answered @answered do |question|
    json.code question.code
    json.text question.text
    json.kind question.kind
    json.options question.options
    json.context question.context
    json.answer question.answer
    json.free question.free
    json.run question.run
    json.source question.source
    json.answered_on question.answered_on&.iso8601
  end
end

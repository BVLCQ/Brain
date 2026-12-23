json.data do
  json.kinds @queue.kinds
  json.counts @queue.counts
  json.total @queue.total
  json.items @items do |item|
    json.kind item.kind
    json.code item.code
    json.title item.title
    json.why item.why
    json.effect item.effect
    # Every line the gate would show him of what his yes does; an agent that relays it shows him all of them first.
    json.plan item.plan&.lines&.map { Gate::Dialog.shown(it) }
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

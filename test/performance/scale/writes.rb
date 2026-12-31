# The acts that write, each on records of its own so that every run does the whole of it, by a token's call, and the clicks that
# flush to the drive, whose wall time says more than their processor time.
session = ActionDispatch::Integration::Session.new(Rails.application)
session.host! "127.0.0.1"
bearer = Current.set(presence: "owner") { AccessToken.issue(name: "Medida", scopes: %w[ read write relay ]).token }
call = ->(path, method: :post, **params) {
  session.public_send(method, path, params: params.merge(quote: "pode").to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer #{bearer}" })
  raise "#{path} answered #{session.response.status}: #{session.response.body.truncate(300)}" unless session.response.successful?
  session.response.body.bytesize
}
owner = ->(&act) { Current.set(presence: "owner", via: "ui") { act.call } }
words = Enumerator.new { |all| (0..).each { |number| all << "x#{number.to_s(26).tr("0-9a-p", "a-z").rjust(4, "a")}" } }
open_tasks = Task.active.mine.order(:id).offset(20).pluck(:code).each

READINGS.take("open a task") { call.("/tarefas", title: "Comprar #{words.next}", list: "mine", due: "sex") }
READINGS.take("edit a task", before: -> { open_tasks.next }) { call.("/tarefas/#{it}", method: :patch, priority: "alta", effort: "45m") }
READINGS.take("close a task", before: -> { open_tasks.next }) { call.("/tarefas/#{it}/conclusao", how: "feito") }
READINGS.take("undo a closing", before: -> { open_tasks.next.then { |code| owner.() { Task.find_by_code!(code).close(how: "feito") }; Event.where(action: "task_closed").last.id } }) { call.("/eventos/#{it}/desfazer") }
READINGS.take("add a note to a task of many", before: -> { words.next }) { |body| owner.() { Task.find_by_code!("TASK-0003").add_note(body) }; nil }
READINGS.take("add a decision") { call.("/decisoes", title: "Fica #{words.next}", decided_by: %w[ voce ]) }

propose = -> {
  Array.new(10) do
    Current.set(**DemoContent::AGENT) { Proposal.propose(kind: "atualizar-acao", target: open_tasks.next, evidence: "SRC-0001", summary: "Vale rever #{words.next}?", prov: "observado", source: "SRC-0001").code }
  end
}
READINGS.take("accept ten proposals at once", runs: 3, warmup: 1, before: propose) { |codes| owner.() { raise "refused" if Proposal.accept_batch(codes).failed.any? }; nil }

READINGS.take("take a document in") { owner.() { Original.capture(io: StringIO.new("# #{words.next}\n"), filename: "nota.md") }; nil }
READINGS.take("write what a document says and file it", before: -> { owner.() { Original.capture(io: StringIO.new("# #{words.next}\n"), filename: "nota.md") } }) do |original|
  Current.set(**DemoContent::AGENT) { Artifact.write(original:, kind: "nota", title: "Nota #{words.next}", prov: "observado"); original.process(prov: "observado", source: original.code) }
  nil
end
# In a folder that is not hidden, wherever the copy is: Brain takes nothing from a hidden one.
folder = Pathname(Dir.mktmpdir("brain-pasta-", "/tmp")).realpath
begin
  files = ->(count) { Array.new(count) { words.next.then { |name| folder.join("#{name}.md").tap { |file| file.write("# #{name}\n") }.to_s } } }
  [ 1, 10 ].each do |count|
    READINGS.take("move #{count} of his files into Brain", runs: 3, warmup: 1, before: -> { files.(count) }) do |paths|
      drop = owner.() { Original.drop(paths:, move: true) }
      raise "took #{drop.captured.size} of #{count}" unless drop.captured.size == count
      nil
    end
  end
ensure
  folder.rmtree
end
READINGS.take("flush a commit to the drive (a moved file's)", before: -> { owner.() { Task.find_by_code!("TASK-0003").add_note(words.next) } }) { Original::Shelf.durable.commit; nil }
READINGS.take("purge a conversation", before: -> { Conversation.kept.recent.first.tap { |kept| owner.() { kept.discard } } }) { it.purge_now(now: 1.minute.from_now); nil }

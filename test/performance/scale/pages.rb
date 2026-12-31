# Every page of the menu and of Configurações, a record's page of each kind with a long history, ⌘K, the search, the timeline and
# the drawer, as the owner's browser asks for them.
require Rails.root.join("test/support/route_pages")

session = ActionDispatch::Integration::Session.new(Rails.application)
session.host! "127.0.0.1"
session.get "/session/new", params: { code: LaunchCode.mint }
abort "could not sign in: #{session.response.status}" unless session.response.redirect?

Current.set(presence: "owner") { %w[ focus reports ].each { |name| Extension.turn_on(name) unless Extension.on.exists?(name:) } }

project = Project.find(Task.where.not(project_id: nil).group(:project_id).order(Arel.sql("COUNT(*) DESC")).limit(1).pick(:project_id))
records = [
  *[ Task, Decision, Win ].map { |model| "#{Nav.record_path(longest(model).code)}" },
  "/tarefas/TASK-0003",
  "/pessoas/marina-demo", "/pessoas/voce",
  *%w[ projetos registros exportar ].map { "/planejamento/#{project.goal.code}?aba=#{it}" }, "/planejamento/#{project.goal.code}", "/planejamento/#{project.code}",
  *[ Question.pending, Proposal.pending ].map { Nav.record_path(it.order(:id).last.code) },
  *%w[ original resumo ].map { "/documentos/#{Artifact.order(:id).last.original.code}?aba=#{it}" },
  "/perguntas/#{Conversation.order(:id).last.id}", "/execucoes/#{Run.order(:id).last.id}",
  "/portfolio/#{Opportunities::Opportunity.order(:id).last.code}", "/portfolio/processos/#{Processes::Process.order(:id).last.code}"
]
panels = [ "/ir-para?q=", "/ir-para?q=conferir", "/ir-para?q=TASK-0003", "/ir-para?q=baba", "/atividade" ]

pages = RoutePages.all(records: false).reject { it.start_with?("/configuracao/", "/configuracoes/agentes/autorizar", "/portfolio/pastas") }
[ *pages, *records, *panels ].uniq.each do |path|
  READINGS.take(path) do
    session.get path
    raise "answered #{session.response.status}" unless session.response.successful?
    session.response.body.bytesize
  end
end

READINGS.take("an open page asks what it missed") { Event.last_heard && nil }

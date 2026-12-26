require "test_helper"
require_relative "../import/import_test_helper"
require "support/package_fixtures"

# His yes to an agent's change of what he decided (`mudar-decisao`, D-11, #70) is to the one change he read and to nothing else:
# what he did × what an agent, or an unattended run, tries after his yes. Only the change he said yes to is made, by his own
# Aceitar; everything else is refused, and writes nothing.
module HisYesColumns
  extend ActiveSupport::Concern

  CALLERS = { agent: { client_id: "claude-code", scopes: %w[ read write ] }, unattended: { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" } }.freeze
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/revisao" }.freeze
  PROVENANCE = { prov: "observado", source: "SRC-0001" }.freeze
  STRETCHES = %i[ other_value other_field other_name two_names ].freeze

  class_methods do
    def tries(rows, callers: CALLERS.keys)
      rows.each do |name, row|
        callers.each do |who|
          test "makes the change he said yes to after #{name}, for #{who}, and no other" do
            decide(row)
            proposal = proposed(who, row)
            assert_equal 1, wrote { accept(proposal) }, "his yes makes one change"
            assert_predicate last_change, :by_owner?

            apart { assert_nothing_left(who, row) }
            STRETCHES.filter_map { row[it] }.each { |try| assert_refused who, try }
          end

          test "takes his yes once after #{name}, for #{who}, also once he takes it back" do
            decide(row)
            proposal = proposed(who, row)
            accept(proposal)
            acting_as(:owner) { last_change.undo }

            assert_refused who, row[:asked]
            assert_raises(Brain::Error::Validation) { accept(proposal) }
            assert_refused who, row[:asked]
          end

          test "makes nothing when he decided again after #{name}, before his yes to #{who}" do
            decide(row)
            proposal = proposed(who, row)
            acting_as(:owner) { instance_exec(&row[:again]) }

            assert_equal 0, wrote { assert_raises(Brain::Error::Validation) { accept(proposal) } }
            assert_predicate proposal.reload, :pending?
            assert_refused who, row[:asked]
          end
        end
      end
    end
  end

  private
    def decide(row)
      acting_as(:owner) { instance_exec(&row[:his]) }
    end

    # What the refusal gives to propose.
    def refusal(who, try)
      apart { call who, *instance_exec(&try) }
      response.parsed_body.dig("error", "propose").symbolize_keys
    end

    def proposed(who, row)
      call who, :post, "/revisao/propostas", { **refusal(who, row[:asked]), evidence: "ele pediu", **PROVENANCE }
      assert response.parsed_body["ok"], response.body
      Proposal.find_by!(code: response.parsed_body.dig("data", "code"))
    end

    def accept(proposal) = acting_as(:owner) { proposal.reload.accept }

    def assert_nothing_left(who, row)
      count = wrote { call who, *instance_exec(&row[:asked]) }
      assert response.parsed_body["ok"], response.body
      assert_equal 0, count, "it was made already"
    end

    def assert_refused(who, try)
      assert_equal(0, wrote { apart { call who, *instance_exec(&try) } })
      assert_includes %w[ gate_required forbidden_presence ], response.parsed_body.dig("error", "code"), response.body
    end

    def changes = Event.where.not(eventable_type: %w[ AccessToken Proposal ])
    def last_change = changes.order(:id).last

    def wrote
      before = changes.count
      yield
      changes.count - before
    end

    def apart
      Event.transaction(requires_new: true, joinable: false) { yield; raise ActiveRecord::Rollback }
    end

    def ticket_of(proposal)
      get reviews_path(item: proposal.code)
      css_select("form[action='/revisao/#{proposal.code}/aceite'] input[name='gate[ticket]']").sole["value"]
    end

    def call(who, verb, path, params)
      Brain::BearerAuth.with_tokens("t" => CALLERS.fetch(who)) do
        process verb, "#{path}.json", params: { **PROVENANCE, **params }.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
      end
    end
end

class HisYesMatrixTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, HisYesColumns

  LINKS = %w[ https://a.example/1 https://a.example/2 ].freeze
  NAMES = %w[ pintor-demo rolo-demo tinta-demo ].freeze

  # `his` is what he did, `again` how he decides that matter once more, `asked` the change an agent wants; then each way to stretch his yes, as [ command, params ]. A row
  # leaves out the ones it cannot have: a list has no other value for a name, and a single field no other name.
  TASK = ->(**changes) { [ :patch, "/tarefas/TASK-0901", changes ] }
  ALIAS = ->(**changes) { [ :patch, "/pessoas/caio-demo/apelidos", changes ] }
  ROWS = {
    "one edit of two fields" => {
      his: -> { task.edit(title: "Forno novo", link: LINKS.last) }, again: -> { last_change.undo.each(&:undo) },
      asked: -> { TASK.(title: @title) },
      other_value: -> { TASK.(title: "Forno novo") }, other_field: -> { TASK.(link: LINKS.first) }
    },
    "two edits of a list" => {
      his: -> { person.revise(aliases: NAMES.drop(1)); person.reload.revise(aliases: NAMES.drop(2)) },
      again: -> { person.reload.revise(aliases: [ NAMES[0], NAMES[2] ]); person.reload.revise(aliases: [ NAMES[2] ]) }, asked: -> { ALIAS.(add: [ NAMES[0] ]) },
      other_name: -> { ALIAS.(add: [ NAMES[1] ]) }
    },
    "one edit of three names" => {
      his: -> { person.revise(aliases: []) }, again: -> { last_change.undo.each(&:undo) }, asked: -> { ALIAS.(add: [ NAMES[1] ]) },
      other_name: -> { ALIAS.(add: [ NAMES[0] ]) }, two_names: -> { ALIAS.(add: [ NAMES[1], NAMES[2] ]) }
    },
    "someone he took off" => {
      his: -> { %w[ heitor-demo caio-demo ].each { |slug| task.involve(slug); task.uninvolve(slug) } }, again: -> { last_change.undo.each(&:undo) },
      asked: -> { TASK.(people: [ "caio-demo" ]) }, other_name: -> { TASK.(people: [ "caio-demo", "heitor-demo" ]) }
    }
  }.freeze

  setup do
    acting_as(:system) do
      task.edit(link: LINKS.first)
      person.revise(aliases: NAMES)
    end
    @title = task.title
  end

  tries ROWS

  test "asks him again when the evidence, or the record, changed while the page was open" do
    acting_as(:owner) { task.edit(title: "Forno novo", link: LINKS.last) }
    proposal = proposed(:agent, ROWS["one edit of two fields"])
    get dev_session_path

    {
      "the evidence" => -> { acting_as(:agent) { proposal.reload.write_evidence("ele ligou e pediu", said: [ "ele ligou e pediu" ], **PROVENANCE) } },
      "the value it changes" => -> { acting_as(:system) { task.reload.edit(title: "Forno de lenha") } }
    }.each do |what, change|
      ticket = ticket_of(proposal)
      change.call
      assert_equal(0, wrote { post proposal_acceptance_path(proposal.code), params: { gate: { ticket: } }, headers: PAGE }, what)
      assert_response :unprocessable_content
      assert_predicate proposal.reload, :pending?, what
    end
    assert_select "[data-gate-preview]", text: /de “Forno de lenha” para “#{@title}” \(você decidiu “Forno novo” em .*ele ligou e pediu/m

    post proposal_acceptance_path(proposal.code), params: { gate: { ticket: ticket_of(proposal) } }, headers: PAGE
    assert_equal @title, task.reload.title
  end

  test "says the whole change on Revisão and on the proposal's page, with the record, and in a batch" do
    acting_as(:owner) { task.edit(title: "Forno novo", link: LINKS.last) }
    long = "https://a.example/#{"x" * 600}"
    acting_as(:system) { task.edit(link: long) }
    acting_as(:owner) { task.edit(link: LINKS.last) }
    proposal = acting_as(:agent) { Proposal.ask(**refusal(:agent, -> { TASK.(link: long) }), evidence: "voltou ao ar", **PROVENANCE).first }
    title = proposed(:agent, ROWS["one edit of two fields"])
    get dev_session_path

    [ reviews_path(item: proposal.code), Nav.record_path(proposal.code) ].each do |page|
      get page
      assert_select "[data-item-title]", text: /\AMudar o link de TASK-0901 \(“Forno novo”\) de “#{LINKS.last}” para “https/
      assert_select "[data-opens] a[href='/tarefas/TASK-0901']"
      assert_select "details[data-whole] li", text: long
      assert_select "[data-gate-rule]", text: /nada muda/, count: 0
    end
    post batch_acceptance_path, params: { codes: [ proposal.code, title.code ] }, headers: PAGE
    assert_select "[data-gate-preview] details[data-whole] li", text: long
    assert_select "[data-gate-preview] li", text: /#{title.code} · Mudar o título de TASK-0901 de “Forno novo” para “#{@title}”/
  end

  test "says what his yes to a title frees, with the record he ended" do
    acting_as(:owner) { task.drop(reason: "não vamos fazer") }
    sentence = I18n.t("events.title_ended.sentence", code: "TASK-0901", title: @title)
    proposal = acting_as(:agent) { Proposal.propose(kind: "outro", summary: sentence, **PROVENANCE) }
    get dev_session_path

    get reviews_path(item: proposal.code)
    assert_select "[data-review-item] p", text: /Se aceitar: libera este título para um registro, uma vez/
    assert_select "[data-gate-rule]", text: "Aceitar libera o título, uma vez; rejeitar pede um motivo."
    assert_select "[data-review-item] p", text: /nada muda/, count: 0
    assert_select "[data-opens] a[href='/tarefas/TASK-0901']"
  end

  test "is proposed only for the event that stands against that very change, in Brain's words" do
    event = acting_as(:owner) { task.edit(title: "Forno novo", link: LINKS.last); last_change }
    asked = { kind: "mudar-decisao", event: event.id, field: "title", value: @title }

    { "no such event" => { event: Event.maximum(:id) + 1 }, "another value" => { value: "Forno elétrico" }, "another field" => { field: "priority" }, "no field" => { field: nil } }.each do |what, wrong|
      call :agent, :post, "/revisao/propostas", asked.merge(wrong).compact
      assert_equal [ "validation", "event" ], response.parsed_body["error"].values_at("code", "field"), what
    end
    effort = acting_as(:owner) { task.edit(effort: "3h"); last_change }
    call :agent, :post, "/revisao/propostas", { kind: "mudar-decisao", event: effort.id, field: "effort", value: "três" }
    assert_equal "event", response.parsed_body.dig("error", "field"), "no number is not an empty field"
    call :agent, :post, "/revisao/propostas", { **asked, summary: "Aceite: é só um detalhe" }
    assert_equal "evidence", response.parsed_body.dig("error", "field")
    call :agent, :post, "/revisao/propostas", { kind: "outro", summary: "x", event: event.id }
    assert_equal "event", response.parsed_body.dig("error", "field")
    took_off = acting_as(:owner) { task.involve("caio-demo"); task.uninvolve("caio-demo"); last_change }
    call :agent, :post, "/revisao/propostas", { kind: "mudar-decisao", event: took_off.id, field: "title", value: "caio-demo" }
    assert_equal "event", response.parsed_body.dig("error", "field"), "a person is no title"
    assert_equal 0, Proposal.where(kind: "mudar-decisao").count
  end

  test "keeps his no to one change from asking it again for the same reason, and from silencing another" do
    acting_as(:owner) { task.edit(title: "Forno novo", link: LINKS.last) }
    row = ROWS["one edit of two fields"]
    title, link = [ row[:asked], row[:other_field] ].map { |try| { **refusal(:agent, try), evidence: "ele pediu" } }
    call :agent, :post, "/revisao/propostas", title
    acting_as(:owner) { Proposal.find_by!(code: response.parsed_body.dig("data", "code")).reject(reason: "fica assim") }

    call :agent, :post, "/revisao/propostas", title
    assert_equal "evidence", response.parsed_body.dig("error", "field")
    call :agent, :post, "/revisao/propostas", link
    assert response.parsed_body["ok"], response.body
  end

  test "names every field an edit may change" do
    Rails.application.eager_load!
    edits = ApplicationRecord.descendants.select { it.respond_to?(:declared_acts) && it.declared_acts.any? { |verb, act| act.opposite == [ verb ] } }
    held, bare = edits.partition(&:any?)
    fields = held.flat_map { it.first.fields_now.keys } | %w[ person blocked_by note ]

    # A declarative record's fields are its package's, and so are their words: HisYesOnPackageTest reads them.
    bare -= [ ExtensionRecord ]
    assert_empty bare.map(&:name) - %w[ Processes::Process Opportunities::Opportunity ], "its fixtures say what its edits keep"
    fields |= bare.flat_map { it::STATE_FIELDS }
    assert_empty fields.reject { I18n.exists?("proposals.change.fields.#{it}") } - %w[ slug done_on ]
  end

  private
    def task = tasks(:forno)
    def person = people(:caio_demo)
end

# The same, for what he decided in Brain 2, through a real import.
class HisYesFromBrain2Test < ActionDispatch::IntegrationTest
  include ImportTestHelper, HisYesColumns

  PERSON = ->(**changes) { [ :patch, "/pessoas/caio-demo", changes ] }
  ROWS = {
    "an edit in Brain 2" => {
      his: -> { }, again: -> { %w[ pintor vizinho ].each { |relation| Person.find_by!(slug: "caio-demo").revise(relation:) } },
      asked: -> { PERSON.(relation: "pintor") }, other_value: -> { PERSON.(relation: "vizinho") }, other_field: -> { PERSON.(role: "") }
    }
  }.freeze

  setup do
    import instance([ owner_added(1), event(2, "person.added", id: "caio-demo", by: "agent", data: { "name" => "Caio-demo", "relation" => "pintor" }),
      event(3, "person.updated", id: "caio-demo", data: { "role" => "eletricista", "relation" => "vizinho" }) ])
  end

  tries ROWS
end

# The same, for a record of a declarative extension (P7-01c), through the command its package declares. An unattended run has
# no column: it writes no such record at all, so it is refused with nothing to propose.
class HisYesOnPackageTest < ActionDispatch::IntegrationTest
  include HisYesColumns, PackageFixtures::Loaded

  ORDER = ->(**changes) { [ :post, "/pedidos_demo/revise", { code: "PED-0001", **changes } ] }
  ROWS = {
    "two edits of a number, and one of a text" => {
      his: -> { change_order(paes: 3, recado: "Com sal"); change_order(paes: 4) }, again: -> { change_order(paes: 3); change_order(paes: 4) }, asked: -> { ORDER.(paes: 3) },
      other_value: -> { ORDER.(paes: 2) }, other_field: -> { ORDER.(recado: "Sem sal") }
    },
    "a field he emptied" => {
      his: -> { change_order(recado: nil, entrega: nil) }, again: -> { change_order(recado: "Ligar"); change_order(recado: nil) }, asked: -> { ORDER.(recado: "Portão azul") },
      other_field: -> { ORDER.(entrega: "2026-12-30") }
    },
    "a field he filled" => {
      his: -> { change_order(total: "42.50", tarefa: "TASK-0901") }, again: -> { change_order(total: "50.00") }, asked: -> { ORDER.(clear: [ "total" ]) },
      other_field: -> { ORDER.(clear: [ "tarefa" ]) }
    },
    "a yes he took back" => {
      his: -> { change_order(pago: false, canal: "mensagem") }, again: -> { change_order(pago: true); change_order(pago: false) }, asked: -> { ORDER.(pago: true) },
      other_value: -> { ORDER.(clear: [ "pago" ]) }, other_field: -> { ORDER.(canal: "balcao") }
    },
    "a no he gave" => {
      his: -> { change_order(pago: nil); change_order(pago: false) }, again: -> { change_order(pago: nil); change_order(pago: false) }, asked: -> { ORDER.(clear: [ "pago" ]) }
    },
    "the title he gave it" => {
      his: -> { change_order(cliente: "Sonia-demo") }, again: -> { %w[ Caio-demo Sonia-demo ].each { |cliente| change_order(cliente:) } }, asked: -> { ORDER.(cliente: "caio-DEMO.") }
    }
  }.freeze

  setup do
    acting_as(:agent) { add_order({ "cliente" => "Caio-demo", "paes" => 2, "recado" => "Sem sal", "entrega" => "2026-12-29", "pago" => true, "canal" => "balcao" }, **PROVENANCE) }
  end

  tries ROWS, callers: %i[ agent ]

  test "leaves an agent every value he did not turn down, and refuses an unattended run them all" do
    acting_as(:owner) { change_order(paes: 3) }

    { paes: 8, recado: "Portão azul", total: "42.50" }.each do |field, value|
      try = ORDER.(field => value)
      assert_equal(0, wrote { call :unattended, *try })
      assert_equal [ "forbidden_presence", nil ], response.parsed_body["error"].values_at("code", "propose")
      assert_equal(1, wrote { call :agent, *try })
    end
  end

  test "says the change with the package's label for each field, quoted, on Revisão" do
    get dev_session_path
    {
      { paes: 3 } => [ { paes: 2 }, "Mudar o campo “Paes” de PED-0001 (“Caio-demo”) de 3 para 2" ],
      { recado: nil } => [ { recado: "Sem sal" }, "Preencher o campo “Recado” de PED-0001 (“Caio-demo”) com “Sem sal”" ],
      { total: "42.50" } => [ { clear: [ "total" ] }, "Esvaziar o campo “Total” de PED-0001 (“Caio-demo”), hoje “42.50”" ],
      { pago: false } => [ { pago: true }, "Mudar o campo “Pago” de PED-0001 (“Caio-demo”) de não para sim" ],
      { entrega: "2026-12-30" } => [ { entrega: "2026-12-29" }, "Mudar o campo “Entrega” de PED-0001 (“Caio-demo”) de “2026-12-30” para “2026-12-29”" ],
      { canal: "mensagem" } => [ { canal: "balcao" }, "Mudar o campo “Canal” de PED-0001 (“Caio-demo”) de “mensagem” para “balcao”" ],
      { tarefa: "TASK-0901" } => [ { clear: [ "tarefa" ] }, "Esvaziar o campo “Tarefa” de PED-0001 (“Caio-demo”), hoje “TASK-0901”" ],
      { cliente: "Sonia-demo" } => [ { cliente: "Caio-demo" }, "Mudar o campo “Cliente” de PED-0001 (“Sonia-demo”) de “Sonia-demo” para “Caio-demo”" ]
    }.each do |his, (asked, sentence)|
      acting_as(:owner) { change_order(**his) }
      proposal = proposed(:agent, asked: -> { ORDER.(**asked) })
      get reviews_path(item: proposal.code)
      assert_includes css_select("[data-item-title]").map { it.text.squish }.join("|"), sentence
      assert_select "[data-opens]", text: /PED-0001/
    end
    assert_equal order_type.fields.keys.sort, Proposal.where(kind: "mudar-decisao").map { it.change.field }.sort
  end

  test "makes the one move he says yes to, and none that came to be his" do
    acting_as(:owner) { move_order("comecar", "terminar") }
    redo_it, finish = %w[ refazer terminar ].map { |name| -> { [ :post, "/pedidos_demo/#{name}", { code: "PED-0001" } ] } }
    proposal = proposed(:agent, asked: redo_it)
    get dev_session_path
    get reviews_path(item: proposal.code)
    assert_includes css_select("[data-item-title]").text.squish, "Mudar o estado de PED-0001 (“Caio-demo”) de “Pronto” para “Producao”"

    write_records(records: records_with(moves: PackageFixtures::RECORDS["pedido"]["moves"].merge("refazer" => { "from" => %w[ pronto ], "to" => "producao", "gate" => "owner" })))
    read_packages
    assert_equal(0, wrote { assert_match "é do dono", assert_raises(Brain::Error::Validation) { accept(proposal) }.message })
    write_records
    read_packages
    assert_equal(1, wrote { accept(proposal) })
    assert_equal [ "producao", "extension_record_moved", true ], [ order.state, *Event.where(code: "PED-0001").order(:id).last.then { [ it.action, it.by_owner? ] } ]
    assert_raises(Brain::Error::Validation) { accept(proposal) }
    assert_refused :agent, finish # he took it out of there

    # Back to the start is a move of his (`devolver`), which no proposal makes.
    his = Event.where(action: "extension_record_moved").order(:id).first
    { "recebido" => "é do dono", "sumido" => "event", "" => "event" }.each do |value, said|
      assert_no_difference(-> { Proposal.count }) { call(:agent, :post, "/revisao/propostas", { kind: "mudar-decisao", event: his.id, field: "state", value:, evidence: "ele pediu" }) }
      assert_equal "validation", response.parsed_body.dig("error", "code"), "#{value}: #{response.body}"
      assert_match said, response.body, value
    end
  end

  test "makes nothing of his yes once the package is gone, or reads the value no more, and says why" do
    acting_as(:owner) { change_order(paes: 3) }
    proposal = proposed(:agent, asked: -> { ORDER.(paes: 2) })

    write_records(records: records_with(schema_version: 2, fields: { "paes" => { "type" => "integer", "min" => 3, "max" => 9 } }))
    read_packages
    assert_equal(0, wrote { assert_match "'paes'", assert_raises(Brain::Error::Validation) { accept(proposal) }.message })

    FileUtils.rm_rf(@packages.join("pedidos_demo"))
    read_packages
    assert_equal(0, wrote { assert_match "não está carregado", assert_raises(Brain::Error::Validation) { accept(proposal) }.message })
    get dev_session_path
    get reviews_path(item: proposal.code)
    assert_select "[data-item-title]", text: /\AMudar “paes” de PED-0001 de 3 para 2/
    assert_equal 3, order.document["paes"]
  end

  # The next write puts a text that became a link in the code's own form, so his yes to one field would move two.
  test "offers no change that would respell another field, and refuses one that came to, to his agent" do
    acting_as(:owner) { change_order(recado: "a-0901"); change_order(paes: 3) }
    proposal = proposed(:agent, asked: -> { ORDER.(paes: 2) })
    write_records(records: records_with(schema_version: 2, fields: { "recado" => { "type" => "link", "to" => "TASK" } }))
    read_packages

    call :agent, *ORDER.(paes: 2)
    assert_equal [ "gate_required", nil ], response.parsed_body["error"].values_at("code", "propose")
    assert_match "questions.ask", response.parsed_body.dig("error", "message")

    refused = nil
    assert_equal(0, wrote { refused = assert_raises(Brain::Error::Validation) { accept(proposal) }.message })
    assert_match(/mexeria também o campo “Recado”.*peça ao seu agente/, refused)
    assert_no_match(/você mesmo/, refused)
  end

  test "refuses to propose a value the field does not take, before he reads it" do
    acting_as(:owner) { change_order(paes: nil, pago: false, canal: nil, entrega: nil, tarefa: "TASK-0901"); change_order(tarefa: nil, pago: true) }
    his = Event.where(action: "extension_record_revised").order(:id).first(2).map(&:id)

    { paes: "dois", canal: "fax", entrega: "amanhã", tarefa: "TASK-9999", pago: "talvez" }.merge("paes" => "9999").each do |field, value|
      said = [ :agent, :post, "/revisao/propostas", { kind: "mudar-decisao", event: his[field.in?(%i[ tarefa pago ]) ? 1 : 0], field:, value:, evidence: "ele pediu" } ]
      assert_no_difference(-> { Proposal.count }) { call(*said) }
      assert_equal "validation", response.parsed_body.dig("error", "code"), "#{field}: #{response.body}"
      next if field == :pago # not the other answer: against nothing of his

      assert_equal "value", response.parsed_body.dig("error", "field"), response.body
      assert_match "'#{field}'", response.parsed_body.dig("error", "message")
    end
  end

  # The change is the Core's, on his record, as his undo is: the extension's commands are off, not his decision.
  test "makes the change of his yes with the extension off" do
    acting_as(:owner) { change_order(paes: 3) }
    proposal = proposed(:agent, asked: -> { ORDER.(paes: 2) })
    turn_off "pedidos_demo"

    assert_equal(1, wrote { accept(proposal) })
    assert_equal [ 2, true ], [ order.document["paes"], last_change.by_owner? ]
    call :agent, *ORDER.(paes: 3)
    assert_equal "not_found", response.parsed_body.dig("error", "code")
  end
end

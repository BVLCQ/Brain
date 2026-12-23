require "test_helper"
require_relative "../import/import_test_helper"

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
    def tries(rows)
      rows.each do |name, row|
        CALLERS.each_key do |who|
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

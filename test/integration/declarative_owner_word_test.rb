require "test_helper"
require "support/package_fixtures"

# What the owner decided on a record of a declarative extension, and the commands of its package that would take it back
# (OwnerWordMatrix, D-11, P7-01c). The package is this test's own, so its commands are not in the sweep of the others
# (OwnerWordSweepTest): the last test here asks the same of every act a package may declare.
class DeclarativeOwnerWordTest < ActionDispatch::IntegrationTest
  include OwnerWordMatrix, PackageFixtures::Loaded

  ROWS = {
    "pedidos_demo.create" => {
      "an order he took back" => [ -> { remove_order }, { cliente: "caio-DEMO." } ],
      "an order of his own he took back" => [ -> { remove_order; remove_order(add_order({ "cliente" => "Sonia-demo" })) }, { cliente: "Sonia-demo", paes: 9 } ]
    },
    "pedidos_demo.revise" => {
      "a number he changed" => [ -> { change_order(paes: 3) }, { code: "PED-0001", paes: 2 } ],
      "a number he changed long ago" => [ -> { change_order(paes: 3); change_order(paes: 4) }, { code: "PED-0001", paes: 2 } ],
      "a field he emptied" => [ -> { change_order(recado: nil) }, { code: "PED-0001", recado: "Portão azul" } ],
      "a field he filled" => [ -> { change_order(total: "42.50") }, { code: "PED-0001", clear: [ "total" ] } ],
      "a yes he took back" => [ -> { change_order(pago: false) }, { code: "PED-0001", pago: true } ],
      "a no, cleared" => [ -> { change_order(pago: false) }, { code: "PED-0001", clear: [ "pago" ] } ],
      "a yes he gave to a field with no answer" => [ -> { change_order(pago: nil); change_order(pago: true) }, { code: "PED-0001", pago: false } ],
      "the title of an order he took back" => [ -> { remove_order(add_order({ "cliente" => "Sonia-demo" })) }, { code: "PED-0001", cliente: "Sonia-demo" } ]
    },
    "pedidos_demo.move" => {
      "a state he took it out of" => [ -> { move_order("comecar", "terminar"); move_order("devolver") }, { code: "PED-0001" } ]
    },
    "pedidos_demo.refazer" => {
      "a state he took it out of, by a move of an agent's" => [ -> { move_order("comecar", "terminar") }, { code: "PED-0001" } ],
      "a state he settled it out of" => [ -> { move_order("comecar", "devolver", "comecar", "terminar") }, { code: "PED-0001" } ]
    }
  }.freeze

  setup do
    by_agent { add_order({ "cliente" => "Caio-demo", "paes" => 2, "recado" => "Sem sal", "pago" => true }, **PROVENANCE.symbolize_keys) }
  end

  holds_his_word ROWS, acts: %w[ ExtensionRecord ]

  test "proves every act of a package that says it guards his word" do
    acts = Brain::Extensions::Declarative::Command::ACTS.reject { |_, act| act[:kind] == "read" }.except("generate") # ReportsTest: it writes no word of his

    assert_equal acts.keys.sort, ROWS.keys.map { PackageFixtures::COMMANDS.dig(it.delete_prefix("pedidos_demo."), "act") }.uniq.sort
    assert_equal [ :guarded ], acts.values.pluck(:owner_word).uniq
  end

  test "lets a title be used that is still in use, or that he gave back" do
    acting_as(:owner) { @other = add_order({ "cliente" => "Caio-demo" }); remove_order(@other) }
    assert_nil refusal_of(:agent, "pedidos_demo.create", { cliente: "Caio-demo" }), "one of two went"

    acting_as(:owner) { remove_order }
    assert_not_nil refusal_of(:agent, "pedidos_demo.create", { cliente: "Caio-demo" })
    acting_as(:owner) { Event.where(action: "extension_record_removed").order(:id).last.undo }
    assert_nil refusal_of(:agent, "pedidos_demo.create", { cliente: "Caio-demo" }), "he put it back"
  end

  test "lets an agent move on a record he moved, to a state he did not take it out of" do
    acting_as(:owner) { move_order("comecar") }
    assert_nil refusal_of(:agent, "pedidos_demo.terminar", { code: "PED-0001" })
  end

  # Two types, or two packages, share no list of titles; and what an agent took back itself is no word of his.
  test "keeps a title he ended to its own type, and to what he ended" do
    by_agent { order.events.sole.undo(**provenance_of(:agent)) }
    assert_nil refusal_of(:agent, "pedidos_demo.create", { cliente: "Caio-demo" })

    write_records("outra_demo", records: { "bolo" => PackageFixtures::RECORDS["pedido"].merge("prefix" => "BOLO") }, commands: { "create" => { "act" => "create", "record" => "bolo" } })
    read_packages
    turn_on_package "outra_demo"
    @entries = nil
    acting_as(:owner) { remove_order(add_order({ "cliente" => "Sonia-demo" })) }
    assert_nil refusal_of(:agent, "outra_demo.create", { cliente: "Sonia-demo" })
    assert_not_nil refusal_of(:agent, "pedidos_demo.create", { cliente: "Sonia-demo" })
  end

  test "takes his yes to a title once" do
    acting_as(:owner) { remove_order }
    call :agent, "proposals.propose", refusal_of(:agent, "pedidos_demo.create", { cliente: "Caio-demo" }).merge("evidence" => "ele ligou")
    acting_as(:owner) { Proposal.find_by!(code: response.parsed_body.dig("data", "code")).accept }

    call :agent, "pedidos_demo.create", { cliente: "Caio-demo" }
    assert response.parsed_body["ok"], response.body
    assert_not_nil refusal_of(:agent, "pedidos_demo.create", { cliente: "Caio-demo" })
  end

  # An undo of what a gate kept for him answers to the switch of the command that does it, as well as to its own (D-14, ADR-0003).
  test "an agent takes back a move of his only with the switch of the command that made it" do
    acting_as(:owner) { move_order("comecar", "terminar"); move_order("devolver") }

    # What he did, then what he undid (the way back is no move of the package), then what he did again.
    %w[ recebido pronto recebido ].each do |state|
      assert_equal state, order.state
      assert_undone_only_with "pedidos_demo.devolver"
      acting_as(:owner) { last_event.undo }
    end
  end

  test "an agent goes back by a move that is his only with the switch of its command, whoever made the one it undoes" do
    by_agent { Brain::Extensions.run("pedidos_demo.move") { order.move("comecar", **provenance_of(:agent)) } }
    assert_undone_only_with "pedidos_demo.devolver"
  end

  test "a way back that is not his asks no switch of its own, and a gate the package dropped since still asks the command's" do
    acting_as(:owner) { move_order("comecar"); move_order("devolver") } # from `producao`, where `comecar` goes back to
    let_agents_bring_all
    turn_limit_off "pedidos_demo.move"
    apart { call :relay, "events.undo", { event_id: last_event.id, quote: "ok" }; assert response.parsed_body["ok"], response.body }

    moves = PackageFixtures::RECORDS.dig("pedido", "moves")
    write_records(records: records_with(moves: { **moves, "devolver" => moves["devolver"].except("gate") }))
    read_packages
    assert_undone_only_with "pedidos_demo.devolver"
  end

  test "nobody brings his yes to an undo of what a package that is gone made, or no command makes any more" do
    acting_as(:owner) { move_order("comecar", "terminar"); move_order("devolver") }
    let_agents_bring_all

    write_records(commands: PackageFixtures::COMMANDS.except("devolver"))
    read_packages
    assert_undo_refused nil

    put_back(@loaded_before)
    assert_undo_refused nil
    acting_as(:owner) { last_event.undo }
    assert_equal "pronto", order.state
  end

  private
    def last_event = order.events.order(:id).last

    # Refused with that one switch off and every other on, and let by with it on, which leaves the record as it was found.
    def assert_undone_only_with(command)
      let_agents_bring_all
      apart { call :relay, "events.undo", { event_id: last_event.id, quote: "ok" }; assert response.parsed_body["ok"], response.body }

      assert_undo_refused turn_limit_off(command)
    end

    # Answers the switch's key.
    def turn_limit_off(command)
      Autonomy::Limits.of_command(command).key.tap do |key|
        Preference.current.then { it.update!(export_defaults: it.export_defaults.deep_merge(Preference::AgentLimits::KEY => { key => false })) }
      end
    end

    def assert_undo_refused(limit)
      assert_no_changes(-> { [ order.state, changes.where(eventable_type: "ExtensionRecord").count ] }) { call :relay, "events.undo", { event_id: last_event.id, quote: "ok" } }
      error = response.parsed_body["error"]
      assert_equal [ "forbidden_presence", limit ], error.values_at("code", "limit"), response.body
      assert_equal I18n.t("autonomy.refusals.limit_none"), error["message"] if limit.nil?
    end
end

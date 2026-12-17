# A controller of the test's own with one command behind each gate that acts on the demo's records (P3-04), drawn on
# routes of the test's own (`draw_gate_fixtures`), so a gate is tried through the whole stack (session or token, scope,
# voice, schema, the gate, the act and its approval) with no production route added. Typed consent is tried on the real
# command that asks it (settings.developer_mode_on). Each action is a domain method that records its event, as a
# command's must.
class GateFixturesController < ApplicationController
  command "fixtures.gate_confirm", on: :confirm, kind: :owner_act, gate: :confirm, inverse: "fixtures.gate_confirm", ui: false, example: {}
  command "fixtures.gate_door", on: :door, kind: :door, gate: :exact_payload, irreversible: true, ui: false, scope: :item,
    params: { title: { type: :string, required: true, max: 300 }, tags: :strings, count: :integer }, example: { title: "x" }
  command "fixtures.gate_structural", on: :structural, kind: :owner_act, gate: :structural, inverse: "fixtures.gate_structural",
    ui: false, scope: :item, params: { title: { type: :string, required: true }, reason: { type: :string, max: 500 } }, example: { title: "x" }
  command "fixtures.gate_reason", on: :reason, kind: :owner_act, gate: :reason, inverse: "fixtures.gate_confirm", ui: false, scope: :item,
    params: { reason: { type: :string, max: 500 }, prov: { type: :string }, source: { type: :string } }, example: {}

  # The submit that races another with the same ticket: the other one's approval lands after this one's check and
  # before its own, which only the unique index can catch.
  command "fixtures.gate_race", on: :race, kind: :owner_act, gate: :confirm, inverse: "fixtures.gate_confirm", ui: false, example: {}

  # Where the door's payload goes: a test moves it to see that a ticket binds the destination too.
  class_attribute :destination, default: "Google Agenda, pelo agente"

  def confirm
    Task.find_by_code!(params[:id]).park
    answer
  end

  def door
    Task.find_by_code!(params[:id]).revise({ title: params[:item][:title] })
    answer
  end

  def structural
    Goal.find_by_code!(params[:id]).revise(title: params[:item][:title], reason: params[:item][:reason])
    answer
  end

  def reason
    Task.find_by_code!(params[:id]).drop(reason: params[:item][:reason], **params[:item].permit(:prov, :source).to_h.symbolize_keys)
    answer
  end

  def race
    Task.find_by_code!(params[:id]).park
    nonce = Gate.verifier.verified(params[:gate][:ticket], purpose: :gate)["nonce"]
    Approval.create!(approvable: Event.last, presence: "owner", via: "ui", command: "fixtures.gate_race", nonce:)
    answer
  end

  private
    def answer
      respond_to do |format|
        format.html { redirect_to "/tarefas", status: :see_other, notice: "feito" }
        format.json { render json: { ok: true, data: { voice: Current.voice } } }
      end
    end

    def gate_destination
      destination
    end
end

module GateFixtures
  def draw_gate_fixtures(&block)
    with_routing do |set|
      set.draw do
        get "dev/session" => "dev/sessions#create"
        post "fixtures/gates/confirm/:id" => "gate_fixtures#confirm"
        post "fixtures/gates/door/:id" => "gate_fixtures#door"
        post "fixtures/gates/structural/:id" => "gate_fixtures#structural"
        post "fixtures/gates/reason/:id" => "gate_fixtures#reason"
        post "fixtures/gates/race/:id" => "gate_fixtures#race"
      end
      block.call
    end
  end
end

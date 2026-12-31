# A controller of the test's own, with one command of each kind and an action that raises each refusal, drawn on routes
# of the test's own (`draw_command_fixtures`). The Core has few commands yet (P3-01), and none whose refusals a request
# can all reach; this is a real request through the whole stack (token, scope, voice, schema, envelope), with no
# production route added. Its commands are not in the catalog: the catalog reads the app's controllers only. They declare
# no gate: the presence table is the voice's alone, and each gate has its own fixtures (GateFixtures).
class CommandFixturesController < ApplicationController
  command "fixtures.read", on: :read_it, kind: :read, params: { limit: :integer, archived: :boolean }, example: {}, ui: false
  command "fixtures.fact", on: :fact, kind: :fact, irreversible: true, ui: false,
    params: { name: { type: :string, required: true }, count: :integer, tags: :strings, day: :date, level: { type: :string, enum: %w[ a b ] } },
    example: { name: "x" }
  command "fixtures.autonomous", on: :autonomous, kind: :autonomous, inverse: "fixtures.fact", ui: false, example: {}
  command "fixtures.owner_act", on: :owner_act, kind: :owner_act, inverse: "fixtures.fact", ui: false, example: {}
  command "fixtures.door", on: :door, kind: :door, irreversible: true, ui: false, example: {}
  command "fixtures.approval", on: :approval, kind: :approval, irreversible: true, ui: false, example: {}
  command "fixtures.refuse", on: :refuse, kind: :read, example: {}, ui: true
  command "fixtures.read_writes", on: :read_writes, kind: :read, example: {}, ui: false

  # Who the request spoke as, to the caller.
  %i[ read_it fact autonomous owner_act door approval ].each do |action|
    define_method(action) do
      render json: { ok: true, data: { voice: Current.voice, presence: Current.presence, quote: Current.quote, via: Current.via,
        signer: Current.actor_name } }
    end
  end

  # A read whose action writes anyway: whether the write went through.
  def read_writes
    Harness.update_all(updated_at: Time.current)
    render json: { ok: true, data: { wrote: true } }
  rescue ActiveRecord::ReadOnlyError
    render json: { ok: true, data: { wrote: false } }
  end

  DETAILS = {
    "usage" => { field: "title" },
    "ambiguous" => { candidates: %w[ marina-demo marina-demo-2 ] },
    "duplicate_suspected" => { candidates: %w[ TASK-0102 ] },
    "validation" => { field: "title" },
    "gate_required" => { review_url: "http://127.0.0.1:8790/revisao/PROP-0031", review_code: "PROP-0031" }
  }.freeze

  # Raises the refusal the path names, or a framework's that the command layer maps to one.
  def fault
    case params[:fault]
    when "in_a_view" then render inline: "<% raise Brain::Error::NotFound %>"
    when "in_a_view_on_a_full_disk" then render inline: "<% raise Brain::Error::DiskRefused %>"
    when "after_the_answer"
      render json: { ok: true }
      raise Brain::Error::NotFound
    when "hiding_a_missing_record"
      begin raise ActiveRecord::RecordNotFound rescue Integer("três") end
    else
      begin raise Brain::Error::NotFound rescue Integer("três") end
    end
  end

  def refuse
    case params[:code]
    when "record_not_found" then raise ActiveRecord::RecordNotFound
    when "param_missing" then params.require(:thing)
    when "record_invalid" then Person.new.tap { it.errors.add(:slug, "não pode ficar vazio") }.then { raise ActiveRecord::RecordInvalid, it }
    else raise Brain::Error.for(params[:code]).new(nil, **DETAILS.fetch(params[:code], {}))
    end
  end
end

module CommandFixtures
  # Those an agent brings his yes to, each with a switch of its own, off (Autonomy::Limits).
  ASKING = %w[ fact autonomous owner_act door approval ].map { "fixtures.#{it}" }.freeze

  def draw_command_fixtures(&block)
    with_routing do |set|
      set.draw do
        get "dev/session" => "dev/sessions#create"
        get "fixtures/read" => "command_fixtures#read_it"
        post "fixtures/fact" => "command_fixtures#fact"
        post "fixtures/autonomous" => "command_fixtures#autonomous"
        post "fixtures/owner_act" => "command_fixtures#owner_act"
        post "fixtures/door" => "command_fixtures#door"
        post "fixtures/approval" => "command_fixtures#approval"
        get "fixtures/fault/:fault" => "command_fixtures#fault"
        get "fixtures/refuse/:code" => "command_fixtures#refuse"
        get "fixtures/read_writes" => "command_fixtures#read_writes"
      end
      block.call
    end
  end
end

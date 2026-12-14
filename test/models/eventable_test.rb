require "test_helper"

class EventableTest < ActiveSupport::TestCase
  # A throwaway record on a temporary table: the domain models arrive from P1-03 on.
  class Loaf < ApplicationRecord
    self.table_name = "eventable_test_loaves"

    include Eventable

    facts :baked
    owner_acts :sold

    def bake(**)
      transaction do
        update!(state: "baked")
        track_event(:baked, **)
      end
    end
  end

  setup do
    ActiveRecord::Base.connection.create_table :eventable_test_loaves, temporary: true, force: true do |t|
      t.string :code
      t.string :state
    end
    @loaf = Loaf.create!(code: "LOAF-0001", state: "dough")
  end

  test "records the action, the record and its code" do
    event = as(presence: "owner") { @loaf.track_event(:shaped, particulars: { "weight" => 800 }) }

    assert_equal "loaf_shaped", event.action
    assert_equal @loaf, event.eventable
    assert_equal "LOAF-0001", event.code
    assert_equal({ "weight" => 800 }, event.particulars)
    assert_equal [ event ], @loaf.events.to_a
  end

  test "reads presence, actor and quote from Current" do
    event = as(presence: "agent", actor_name: "claude-code", quote: "pode fechar") { @loaf.track_event(:shaped) }

    assert_equal "agent", event.presence
    assert_equal "agent", event.actor_kind
    assert_equal "claude-code", event.actor_name
    assert_equal "pode fechar", event.quote
  end

  test "never takes presence, actor or quote from arguments" do
    as(presence: "agent", actor_name: "claude-code") do
      %i[ presence actor_kind actor_name quote ].each do |forged|
        assert_raises(ArgumentError) { @loaf.track_event(:shaped, prov: "doc", forged => "owner") }
      end
    end
    assert_empty Event.all
  end

  test "keeps a presence written into particulars as data only" do
    event = as(presence: "agent", actor_name: "claude-code") do
      @loaf.track_event(:shaped, prov: "observado", particulars: { "presence" => "owner", "actor_kind" => "owner" })
    end

    assert_equal "agent", event.presence
    assert_equal "agent", event.actor_kind
    assert_equal "owner", event.particulars["presence"]
  end

  test "refuses to record without a presence" do
    assert_raises(ActiveRecord::RecordInvalid) { @loaf.track_event(:shaped, prov: "doc") }
    assert_empty Event.all
  end

  test "records the owner's word as a declaration typed in the panel" do
    event = as(presence: "owner") { @loaf.track_event(:shaped) }

    assert_equal [ "owner", "declarado", "painel" ], [ event.actor_kind, event.prov, event.source ]
  end

  test "records an agent relaying the owner as a declaration said in chat" do
    event = as(presence: "agent", actor_name: "claude-code", quote: "isso aconteceu") { @loaf.track_event(:shaped) }

    assert_equal [ "declarado", "chat", "isso aconteceu" ], [ event.prov, event.source, event.quote ]
  end

  test "records the system's steps with the system provenance" do
    event = as(presence: "system") { @loaf.track_event(:shaped) }

    assert_equal [ "system", "sistema", nil ], [ event.actor_kind, event.prov, event.source ]
  end

  test "records an unattended run as autosync" do
    event = as(presence: "unattended", actor_name: "run-42") { @loaf.track_event(:shaped, prov: "observado") }

    assert_equal [ "unattended", "autosync", "run-42" ], [ event.presence, event.actor_kind, event.actor_name ]
  end

  test "lets explicit provenance and source win over the defaults" do
    event = as(presence: "owner") { @loaf.track_event(:shaped, prov: "doc", source: "SRC-0007") }

    assert_equal [ "doc", "SRC-0007" ], [ event.prov, event.source ]
  end

  test "refuses an agent event without provenance" do
    %w[ agent unattended ].each do |presence|
      error = assert_raises(Brain::Error::Validation) { as(presence:) { @loaf.track_event(:shaped) } }

      assert_equal "prov", error.details[:field]
      assert_equal "loaf_shaped: proveniência obrigatória para fatos do agente (doc|observado|declarado|sem-fonte)",
        error.message
    end
    assert_empty Event.all
  end

  test "refuses a provenance outside the list" do
    error = assert_raises(Brain::Error::Validation) { as(presence: "owner") { @loaf.track_event(:shaped, prov: "boato") } }

    assert_equal "loaf_shaped: prov inválida ('boato') — use ['declarado', 'doc', 'observado', 'sem-fonte', 'sistema']",
      error.message
  end

  test "refuses an agent fact without a source" do
    %w[ agent unattended ].each do |presence|
      error = assert_raises(Brain::Error::Validation) { as(presence:) { @loaf.bake(prov: "observado") } }

      assert_equal "source", error.details[:field]
      assert_equal "loaf_baked: source obrigatório (artefato/RAW de onde veio)", error.message
    end
    assert_equal "dough", @loaf.reload.state
    assert_empty Event.all
  end

  test "accepts an agent fact with a source, and an owner fact without one" do
    as(presence: "agent") { @loaf.bake(prov: "doc", source: "SRC-0001") }
    as(presence: "owner") { @loaf.bake }

    assert_equal %w[ loaf_baked loaf_baked ], @loaf.events.pluck(:action)
  end

  test "refuses an owner act while nobody is present" do
    error = assert_raises(Brain::Error::ForbiddenPresence) { as(presence: "unattended") { @loaf.track_event(:sold, prov: "doc") } }

    assert_equal "loaf_sold: proibido no noturno — exige o dono presente (aprovação/envio/publicação)", error.message
    assert_empty Event.all
  end

  test "refuses any owner event while nobody is present" do
    assert_raises(Brain::Error::ForbiddenPresence) do
      as(presence: "unattended", actor_kind: "owner") { @loaf.track_event(:shaped, prov: "doc") }
    end
    assert_empty Event.all
  end

  test "lets the owner, an agent and the system record an owner act" do
    as(presence: "owner") { @loaf.track_event(:sold) }
    as(presence: "agent", quote: "vendi") { @loaf.track_event(:sold) }
    as(presence: "system") { @loaf.track_event(:sold) }

    assert_equal 3, @loaf.events.count
  end

  test "dates the event today in the machine's zone unless told when it happened" do
    travel_to Time.utc(2026, 12, 15, 1, 0) do
      previous, ENV["TZ"] = ENV["TZ"], "Etc/GMT+3"
      Current.reset

      today = as(presence: "owner") { @loaf.track_event(:shaped) }
      earlier = as(presence: "owner") { @loaf.track_event(:shaped, occurred_on: Date.new(2026, 12, 1)) }

      assert_equal Date.new(2026, 12, 14), today.occurred_on
      assert_equal Date.new(2026, 12, 1), earlier.occurred_on
    ensure
      ENV["TZ"] = previous
    end
  end

  test "records the event in the same transaction as the change" do
    as(presence: "owner") do
      Loaf.transaction do
        @loaf.bake
        raise ActiveRecord::Rollback
      end
    end

    assert_equal "dough", @loaf.reload.state
    assert_empty Event.all
  end

  test "keeps the history after the record is deleted" do
    as(presence: "owner") { @loaf.track_event(:shaped) }
    @loaf.destroy!

    assert_equal [ "LOAF-0001" ], Event.where(action: "loaf_shaped").pluck(:code)
  end

  private
    def as(**attributes, &)
      Current.set(**attributes, &)
    end
end

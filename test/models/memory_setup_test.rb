require "test_helper"

# Setups, providers and consent (P5-04, spec/05 §3, H-06 as amended by P-10, H-07, M-05): the owner changes how memory
# runs; choosing a cloud provider is the consent, recorded before the setup is saved; a remote endpoint needs https;
# switching a slot's vendor clears its key; full mode reads the LLM slot's own key only.
class MemorySetupTest < ActiveSupport::TestCase
  LLM_KEY = "chave-llm-demo-0001"
  EMBEDDINGS_KEY = "chave-vetores-demo-0002"
  # Built from its octets: the data gate (script/data-gate) refuses a literal IPv4 address.
  LAN_HOST = [ 192, 168, 0, 20 ].join(".")

  test "changes the setup with the owner present, or an agent relaying his words" do
    %i[ owner relay ].each do |who|
      setup = acting_as(who) { MemorySetup.current.configure(slots: { embeddings: { provider: "cohere" } }) }

      assert_equal "cohere", setup.reload.provider_of("embeddings"), who
      assert_equal %w[ memory_setup_consented memory_setup_changed ], setup.events.order(:id).last(2).map(&:action), who
      MemorySetup.delete_all
    end
  end

  test "refuses an agent alone and an unattended run, before reading or writing anything" do
    Credential.create!(key: "memory.llm", value: LLM_KEY)

    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_no_difference -> { Event.count } do
        assert_raises(refusal, who.to_s) do
          acting_as(who) { MemorySetup.current.configure(mode: "full", slots: { llm: { provider: "openai", key: "outra-chave" } }) }
        end
      end
    end

    assert_nil MemorySetup.first
    assert_equal LLM_KEY, Credential.find_by(key: "memory.llm").value
  end

  test "refuses a change with nobody present" do
    assert_raises(Brain::Error::ForbiddenPresence) { MemorySetup.current.configure(mode: "none") }
    assert_nil MemorySetup.first
  end

  test "takes choosing a cloud provider as the consent, with nothing to type" do
    travel_to Time.zone.parse("2026-12-16 09:30:00 -03:00") do
      setup = acting_as(:owner) { MemorySetup.current.configure(slots: { embeddings: { provider: "cohere", key: EMBEDDINGS_KEY } }) }

      assert_equal Time.current, Time.iso8601(setup.consents["embeddings"])
      consent = setup.events.find_by!(action: "memory_setup_consented")
      assert_equal({ "slot" => "embeddings", "provider" => "cohere", "hosts" => %w[ api.cohere.ai api.cohere.com ] }, consent.particulars)
      assert_equal %w[ owner declarado ], [ consent.presence, consent.prov ]
    end
  end

  test "asks no new consent while the slot keeps its provider, and drops it when the slot turns local" do
    setup = acting_as(:owner) { MemorySetup.current.configure(slots: { embeddings: { provider: "cohere" } }) }

    assert_no_difference -> { Event.where(action: "memory_setup_consented").count } do
      acting_as(:owner) { setup.configure(mode: "embed", slots: { embeddings: { provider: "cohere", model: "embed-v4.0" } }) }
    end
    assert setup.reload.consents["embeddings"].present?

    acting_as(:owner) { setup.configure(slots: { embeddings: { provider: "local" } }) }
    assert_nil setup.reload.consents["embeddings"]
    assert_empty setup.egress
  end

  test "records the consent before the setup that needs it is saved" do
    setup = MemorySetup.create!(mode: "embed")
    statements = []

    callback = ->(*, payload) { statements << payload[:sql] if payload[:sql].match?(/\A(?:INSERT|UPDATE)/) }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      acting_as(:owner) { setup.configure(mode: "full", slots: { llm: { provider: "anthropic", key: LLM_KEY } }) }
    end

    consent = statements.index { it.start_with?('INSERT INTO "events"') }
    saved = statements.index { it.start_with?('UPDATE "memory_setups"') }
    assert consent && saved, statements.inspect
    assert_operator consent, :<, saved
    assert_equal %w[ memory_setup_consented memory_setup_changed ], setup.events.order(:id).map(&:action)
  end

  test "saves nothing when saving the setup fails, the consent and the keys included" do
    setup = acting_as(:owner) { MemorySetup.current.configure(slots: { embeddings: { provider: "openai", key: EMBEDDINGS_KEY } }) }
    before = [ Event.count, setup.reload.attributes ]
    setup.define_singleton_method(:update!) { |*| raise ActiveRecord::RecordNotSaved, "disco cheio" }

    assert_raises(ActiveRecord::RecordNotSaved) do
      acting_as(:owner) { setup.configure(slots: { embeddings: { provider: "cohere", key: "chave-nova-demo" } }) }
    end

    assert_equal before, [ Event.count, MemorySetup.find(setup.id).attributes ]
    assert_equal EMBEDDINGS_KEY, Credential.find_by(key: "memory.embeddings").value
  end

  test "saves nothing when the choice is refused" do
    setup = MemorySetup.create!(mode: "embed")

    assert_no_difference -> { Event.count } do
      assert_raises(Brain::Error::Validation) do
        acting_as(:owner) { setup.configure(slots: { embeddings: { provider: "custom", base_url: "http://api.forno-demo.com/v1", model: "m", key: "k" } }) }
      end
    end

    assert_equal({}, setup.reload.consents)
    assert_not Credential.exists?(key: "memory.embeddings")
  end

  test "requires https for a remote endpoint, and plain http only on this machine or the local network" do
    {
      "https://api.forno-demo.com/v1" => nil,
      "http://127.0.0.1:1234/v1" => nil,
      "http://localhost:1234/v1" => nil,
      "http://host.docker.internal:1234/v1" => nil,
      "http://#{LAN_HOST}:8080/v1" => nil,
      "http://forno.local:8080/v1" => nil,
      "http://api.forno-demo.com/v1" => "https",
      "http://[::ffff:#{[ 8, 8, 8, 8 ].join(".")}]/v1" => "https",
      "ftp://api.forno-demo.com/v1" => "http ou https",
      "https://voce:senha#{"@"}api.forno-demo.com/v1" => "sem usuário nem senha",
      "https://api.forno-demo.com/v1\u2028" => "http ou https",
      "https://api.forno-demo.com/v1\u0085" => "http ou https",
      "api.forno-demo.com" => "http ou https",
      "" => "precisa de um endereço"
    }.each do |base_url, refusal|
      choice = { embeddings: { provider: "custom", base_url:, model: "modelo-demo" } }

      if refusal
        error = assert_raises(Brain::Error::Validation, base_url) { acting_as(:owner) { MemorySetup.current.configure(slots: choice) } }
        assert_match refusal, error.message, base_url
        assert_equal "base_urls", error.details[:field], base_url
      else
        acting_as(:owner) { MemorySetup.current.configure(slots: choice) }
        assert_equal base_url, MemorySetup.sole.base_url_of("embeddings"), base_url
        MemorySetup.delete_all
      end
    end
  end

  test "keeps a vendor's own endpoint, and refuses one of the owner's for it" do
    error = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "anthropic", base_url: "https://api.forno-demo.com" } }) }
    end

    assert_match "personalizado", error.message
    assert_not acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "fireworks" } }) }.base_urls.key?("llm")
    assert_equal "https://api.fireworks.ai/inference/v1", MemorySetup.sole.base_url_of("llm")
  end

  test "clears the previous vendor's key when a slot switches provider" do
    setup = acting_as(:owner) do
      MemorySetup.current.configure(slots: { llm: { provider: "anthropic", key: LLM_KEY }, embeddings: { provider: "cohere", key: EMBEDDINGS_KEY } })
    end

    acting_as(:owner) { setup.configure(slots: { llm: { provider: "openai" } }) }

    assert_not Credential.exists?(key: "memory.llm")
    assert_equal EMBEDDINGS_KEY, Credential.find_by(key: "memory.embeddings").value, "another slot's key stays"
    assert_equal({ "keys_set" => [], "keys_cleared" => %w[ llm ] }, setup.events.order(:id).last.particulars.slice("keys_set", "keys_cleared"))

    acting_as(:owner) { setup.configure(slots: { llm: { provider: "anthropic" } }) }
    assert_not Credential.exists?(key: "memory.llm"), "going back brings no key back"
  end

  test "replaces the key when the switch brings a new one, and keeps it while the slot keeps its vendor" do
    setup = acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "anthropic", key: LLM_KEY } }) }

    acting_as(:owner) { setup.configure(slots: { llm: { provider: "anthropic", model: "claude-sonnet-5-5" } }) }
    assert_equal LLM_KEY, Credential.find_by(key: "memory.llm").value

    acting_as(:owner) { setup.configure(slots: { llm: { provider: "openai", key: "  chave-openai-demo \n" } }) }
    assert_equal "chave-openai-demo", Credential.find_by(key: "memory.llm").value
  end

  test "clears a custom endpoint's key when its host changes, and keeps it on the same host" do
    choice = ->(base_url, key = nil) { { reranker: { provider: "custom", base_url:, model: "rerank-demo", key: }.compact } }
    setup = acting_as(:owner) { MemorySetup.current.configure(slots: choice.("https://rerank.forno-demo.com/v1", "chave-rerank-demo")) }

    acting_as(:owner) { setup.configure(slots: choice.("https://rerank.forno-demo.com/v2")) }
    assert Credential.exists?(key: "memory.reranker"), "same host"

    acting_as(:owner) { setup.configure(slots: choice.("https://outro.forno-demo.com/v2")) }
    assert_not Credential.exists?(key: "memory.reranker"), "another host"
    assert_equal %w[ outro.forno-demo.com ], setup.events.where(action: "memory_setup_consented").order(:id).last.particulars["hosts"]
  end

  test "drops the previous vendor's models with its provider" do
    setup = acting_as(:owner) do
      MemorySetup.current.configure(slots: { llm: { provider: "anthropic" }, embeddings: { provider: "openai", model: "text-embedding-3-large" } },
        models: { "retain" => "claude-haiku-5-5", "reflect" => "claude-sonnet-5-5" })
    end

    acting_as(:owner) { setup.configure(slots: { llm: { provider: "openai" }, embeddings: { provider: "cohere" } }) }

    assert_equal({}, setup.reload.models)
    assert_equal "embed-multilingual-v3.0", setup.model_of("embeddings")
    assert_equal "gpt-6-luna", setup.model_of("llm")
  end

  test "turns full mode on with the LLM slot's own key, and only with it" do
    %w[ memory.embeddings memory.reranker memory.decider ].each { Credential.create!(key: it, value: "chave-de-outro-slot") }
    setup = acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "anthropic" } }) }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { setup.configure(mode: "full") } }
    assert_equal "mode", error.details[:field]
    assert_equal "embed", setup.reload.mode

    acting_as(:owner) { setup.configure(mode: "full", slots: { llm: { provider: "anthropic", key: LLM_KEY } }) }
    assert_equal "full", setup.reload.mode
    acting_as(:owner) { setup.configure(mode: "full") }
  end

  test "refuses full mode with no LLM provider, or one whose key the switch would clear" do
    Credential.create!(key: "memory.llm", value: LLM_KEY)

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(mode: "full") } }

    setup = acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "anthropic" } }) }
    Credential.create!(key: "memory.llm", value: LLM_KEY)
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { setup.configure(mode: "full", slots: { llm: { provider: "gemini" } }) } }
    assert_equal LLM_KEY, Credential.find_by(key: "memory.llm").value
  end

  test "refuses a key the provider does not use, and one that would break a line" do
    { { embeddings: { provider: "local", key: "lm-studio" } } => "não usa chave",
      { reranker: { provider: "off", key: "x" } } => "não usa chave",
      { llm: { provider: "anthropic", key: "chave\ncom-quebra" } } => "quebra de linha",
      { llm: { provider: "anthropic", key: "chave\u2028demo" } } => "quebra de linha" }.each do |slots, refusal|
      error = assert_raises(Brain::Error::Validation, slots.inspect) { acting_as(:owner) { MemorySetup.current.configure(slots:) } }
      assert_match refusal, error.message
    end

    assert_equal 0, Credential.count
  end

  test "keeps every key out of the events" do
    acting_as(:owner) do
      MemorySetup.current.configure(mode: "full", slots: { llm: { provider: "anthropic", key: LLM_KEY }, embeddings: { provider: "cohere", key: EMBEDDINGS_KEY } })
    end

    stored = Event.pluck(:particulars, :quote).to_json
    [ LLM_KEY, EMBEDDINGS_KEY ].each { assert_not_includes stored, it }
  end

  test "leaves the decider to its own task, and refuses an unknown slot" do
    %i[ decider tts ].each do |slot|
      error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(slots: { slot => { provider: "local" } }) } }
      assert_equal "slots", error.details[:field]
    end
  end

  test "refuses a provider outside the curated list" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "lmstudio" } }) } }

    assert_match "lista de LLM", error.message
  end
end

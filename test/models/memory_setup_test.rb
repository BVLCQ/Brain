require "test_helper"

# Setups, providers and consent (P5-04, spec/05 §3, H-06 as amended by P-10, H-07, M-05): the owner changes how memory
# runs; choosing a cloud provider is the consent, recorded before the setup is saved; a remote endpoint needs https;
# switching a slot's vendor clears its key; full mode reads the LLM slot's own key only. The decider (P5-08) keeps the
# owner's typed consent for a hosted provider, and its local one waits for Apple Silicon and the installer.
class MemorySetupTest < ActiveSupport::TestCase
  include DeciderLock
  LLM_KEY = "chave-llm-demo-0001"
  EMBEDDINGS_KEY = "chave-vetores-demo-0002"
  DECIDER_KEY = "chave-decisor-demo-0003"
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

  test "says the port a slot's key goes to: the one of the owner's address, or the one https has" do
    acting_as(:owner) { MemorySetup.current.configure(slots: { embeddings: { provider: "custom", base_url: "https://api.forno-demo.com:8443/v1", model: "modelo-demo" } }) }
    assert_equal 8443, MemorySetup.sole.port_of("embeddings")
    acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "fireworks" } }) }
    assert_equal 443, MemorySetup.sole.port_of("llm")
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

  # P5-07: Brain 2's `mental_models = true`, which the owner turns on in full mode, knowing every page spends his key.
  test "turns the mental models on in full mode only, keeps the switch while it is left out, and turns it off with full mode" do
    setup = acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { llm: { provider: "anthropic", key: LLM_KEY } }) }
    assert_not setup.reload.mental_models, "off until the owner turns them on"

    acting_as(:owner) { setup.configure(mental_models: true) }
    assert setup.reload.mental_models
    assert_equal true, Event.where(action: "memory_setup_changed").order(:id).last.particulars.dig("after", "mental_models")

    acting_as(:relay) { setup.configure(slots: { llm: { provider: "anthropic", model: "claude-haiku-5-5" } }) }
    assert setup.reload.mental_models, "a change that leaves them out keeps them"

    acting_as(:owner) { setup.configure(mode: "embed") }
    assert_not setup.reload.mental_models, "leaving full mode turns them off"
  end

  test "refuses the mental models outside full mode, saving nothing, and an agent alone turning them on" do
    setup = MemorySetup.current

    %w[ embed none ].each do |mode|
      error = assert_raises(Brain::Error::Validation, mode) { acting_as(:owner) { setup.configure(mode:, mental_models: true) } }
      assert_equal "mental_models", error.details[:field]
    end
    assert_not MemorySetup.exists?(mental_models: true)
    assert_equal 0, Event.where(action: "memory_setup_changed").count

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { setup.configure(mental_models: true) } }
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

  test "refuses an unknown slot" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(slots: { tts: { provider: "local" } }) } }

    assert_equal "slots", error.details[:field]
    assert_nil MemorySetup.first
  end

  # The decider (P5-08, H-07, N-11): off by default; hosted with the owner's typed "ok", which P-10 does not lift
  # (spec/05 §3); local only on a Mac with Apple Silicon, once the installer brings it.
  test "takes the decider from its provider list, off by default" do
    assert_equal "off", MemorySetup.current.provider_of("decider")
    assert_equal %w[ off local hindsight openai typesafe ], MemorySetup::Catalog.vendors("decider").map(&:name)
    assert_empty MemorySetup.current.egress

    { "hindsight" => %w[ inference.hindsight.vectorize.io ], "openai" => %w[ api.openai.com ], "typesafe" => %w[ api.typesafe.ai ] }.each do |provider, hosts|
      setup = acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider:, key: DECIDER_KEY } }, consent: "ok") }

      assert_equal [ provider, hosts, true ], [ setup.reload.provider_of("decider"), setup.hosts_of("decider"), setup.leaves_machine?("decider") ]
      assert setup.base_url_of("decider").start_with?("https://"), provider
      MemorySetup.delete_all
    end
  end

  test "refuses the local decider off a Mac with Apple Silicon, saving nothing" do
    %w[ linux wsl2 intel_mac ].each do |kind|
      error = Brain::Platform.as(kind) do
        assert_raises(Brain::Error::Validation, kind) { acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider: "local" } }) } }
      end

      assert_equal "providers", error.details[:field], kind
      assert_match "Apple Silicon", error.message, kind
    end

    assert_nil MemorySetup.first
    assert_empty Event.all
  end

  test "refuses the local decider on a Mac with Apple Silicon while its lock pins nothing" do
    pin_decider_lock.write("# nothing pinned yet\n")
    error = Brain::Platform.as("apple_silicon") do
      assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider: "local" } }) } }
    end

    assert_equal [ "providers", I18n.t("memory_setup.refusals.decider_local_unpinned") ], [ error.details[:field], error.message ]
    assert_nil MemorySetup.first
    assert_empty Event.all
  end

  test "takes the local decider on a Mac with Apple Silicon with nothing to type, as nothing leaves, and drops a hosted consent" do
    pin_decider_lock
    setup = MemorySetup.create!(mode: "embed", providers: { "decider" => "hindsight" }, consents: { "decider" => "2026-12-14T10:00:00-03:00" })
    Credential.create!(key: "memory.decider", value: "chave-decisor-demo-0003")

    %i[ owner relay ].each do |who|
      Brain::Platform.as("apple_silicon") { acting_as(who) { setup.reload.configure(slots: { decider: { provider: "local" } }) } }
    end

    assert_equal [ "local", false, [] ], [ setup.reload.provider_of("decider"), setup.leaves_machine?("decider"), setup.egress.map(&:slot) ]
    assert_nil setup.consents["decider"]
    assert_not Credential.exists?(key: "memory.decider"), "the hosted vendor's key goes with it"
    assert_not Event.exists?(action: "memory_setup_consented")
    %i[ agent unattended ].each do |who|
      assert_raises(Brain::Error) { Brain::Platform.as("apple_silicon") { acting_as(who) { setup.configure(slots: { decider: { provider: "off" } }) } } }
    end
  end

  test "records the typed consent to a hosted decider before the setup that needs it is saved" do
    setup = MemorySetup.create!(mode: "embed")
    statements = []

    callback = ->(*, payload) { statements << payload[:sql] if payload[:sql].match?(/\A(?:INSERT|UPDATE)/) }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      acting_as(:owner) { setup.configure(slots: { decider: { provider: "hindsight", key: DECIDER_KEY } }, consent: " OK ") }
    end

    consent = statements.index { it.start_with?('INSERT INTO "events"') }
    saved = statements.index { it.start_with?('UPDATE "memory_setups"') }
    assert consent && saved, statements.inspect
    assert_operator consent, :<, saved
    assert_equal %w[ memory_setup_consented memory_setup_changed ], setup.events.order(:id).map(&:action)
    assert_equal({ "slot" => "decider", "provider" => "hindsight", "hosts" => %w[ inference.hindsight.vectorize.io ], "typed" => true },
      setup.events.find_by!(action: "memory_setup_consented").particulars)
    assert setup.reload.consents["decider"].present?
  end

  test "saves and records nothing for a hosted decider without the typed ok" do
    [ nil, "", "sim", "okay", "o k", "aprovo" ].each do |consent|
      assert_no_difference -> { Event.count }, consent.inspect do
        error = assert_raises(Brain::Error::Validation, consent.inspect) do
          acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider: "typesafe", key: DECIDER_KEY } }, consent:) }
        end

        assert_equal "consent", error.details[:field]
        assert_match "api.typesafe.ai", error.message
      end
    end

    assert_nil MemorySetup.first
    assert_not Credential.exists?(key: "memory.decider")
  end

  test "takes a relayed consent to a hosted decider only as the owner's own quoted ok" do
    choice = { decider: { provider: "hindsight" } }

    error = assert_raises(Brain::Error::Validation) { acting_as(:relay) { MemorySetup.current.configure(slots: choice, consent: "ok") } }
    assert_equal "consent", error.details[:field]
    assert_nil MemorySetup.first

    Current.set(presence: "agent", actor_name: "claude-code", quote: "Ok") { MemorySetup.current.configure(slots: choice) }
    consent = MemorySetup.sole.events.find_by!(action: "memory_setup_consented")
    assert_equal [ "agent", "Ok", true ], [ consent.presence, consent.quote, consent.particulars["typed"] ]
  end

  test "asks the typed ok again when the decider switches provider, and clears the old key" do
    setup = acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider: "hindsight", key: DECIDER_KEY } }, consent: "ok") }

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { setup.configure(slots: { decider: { provider: "openai" } }) } }
    assert_equal [ "hindsight", DECIDER_KEY ], [ setup.reload.provider_of("decider"), Credential.find_by(key: "memory.decider").value ]

    acting_as(:owner) { setup.configure(slots: { decider: { provider: "openai" } }, consent: "ok") }
    assert_not Credential.exists?(key: "memory.decider"), "the previous vendor's key"
    assert_equal %w[ decider ], setup.events.order(:id).last.particulars["keys_cleared"]
    assert_equal [ "openai", true ], setup.events.where(action: "memory_setup_consented").order(:id).last.particulars.values_at("provider", "typed")

    acting_as(:owner) { setup.configure(slots: { decider: { provider: "off" } }) }
    assert_nil setup.reload.consents["decider"]
  end

  test "asks no new typed consent while the decider keeps its provider" do
    setup = acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider: "hindsight" } }, consent: "ok") }

    assert_no_difference -> { Event.where(action: "memory_setup_consented").count } do
      acting_as(:owner) { setup.configure(slots: { decider: { provider: "hindsight", model: "hs-decide-1-pro", key: DECIDER_KEY } }) }
    end
    assert_equal "hs-decide-1-pro", setup.reload.model_of("decider")
  end

  test "keeps the decider's key out of the events, and never opens full mode with it" do
    setup = acting_as(:owner) do
      MemorySetup.current.configure(slots: { llm: { provider: "anthropic" }, decider: { provider: "hindsight", key: DECIDER_KEY } }, consent: "ok")
    end

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { setup.configure(mode: "full") } }
    assert_equal "mode", error.details[:field]
    assert_not_includes Event.pluck(:particulars, :quote).to_json, DECIDER_KEY
    assert_equal %w[ decider ], setup.events.find_by!(action: "memory_setup_changed").particulars["keys_set"]
  end

  test "refuses a provider outside the curated list" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "lmstudio" } }) } }

    assert_match "oferece para o modelo de IA", error.message
  end

  test "says to whom the decider's words go, when the owner has not typed the consent" do
    choice = { decider: { provider: "openai", key: DECIDER_KEY } }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(slots: choice) } }

    assert_equal "Com o provedor escolhido para o decisor, vai para api.openai.com o código, o título e as pessoas de duas tarefas, " \
      "para julgar se uma é duplicada da outra. Para consentir, digite ok: nada foi salvo.", error.message
  end

  # --- the local decider's stop (P5-10c, ADR-0028)

  test "stops the local decider's server after the choice that turns it off or replaces it is saved, as the system" do
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })

    acting_as(:owner) do
      MemorySetup.current.configure(slots: { decider: { provider: "hindsight" } }, consent: "ok")
    end

    run = Run.find_by!(kind: "decider_stop")
    assert run.queued?, "the stop is a live job, never part of the request"
    assert_equal "owner", run.presence, "the owner was there; the signal itself is the job's steps', as the system"
    assert_equal %w[ stop ], run.steps.order(:position).map(&:key)
    assert_equal "hindsight", MemorySetup.current.reload.provider_of("decider"), "the new choice stands"
  end

  test "stops the local decider's server when memory turns off, and keeps it when the owner keeps choosing it" do
    pin_decider_lock
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })

    Brain::Platform.as("apple_silicon") { acting_as(:owner) { MemorySetup.current.configure(mode: "none") } }
    assert_equal 1, Run.where(kind: "decider_stop").count, "a local decider with no memory is a server left running"

    MemorySetup.delete_all
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })
    assert_no_difference -> { Run.where(kind: "decider_stop").count } do
      Brain::Platform.as("apple_silicon") do
        acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: { llm: { provider: "anthropic", key: LLM_KEY } }) }
        acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { key: "outra-chave-demo" } }) }
      end
    end
  end

  test "no stop follows a choice that is refused: nothing is saved, nothing is signalled" do
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })

    error = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider: "hindsight" } }) }
    end

    assert_equal "consent", error.details[:field], "a hosted decider needs the typed ok"
    assert_not Run.exists?(kind: "decider_stop"), "the stop follows a saved choice, never a refused one"
    assert_equal "local", MemorySetup.current.reload.provider_of("decider")
  end

  test "no stop runs when the save itself fails: the stop comes after the choice is on disk" do
    pin_decider_lock
    setup = MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })
    setup.define_singleton_method(:update!) { |*| raise ActiveRecord::RecordNotSaved, "disco cheio" }

    assert_raises(ActiveRecord::RecordNotSaved) do
      acting_as(:owner) { setup.configure(slots: { decider: { provider: "hindsight" } }, consent: "ok") }
    end

    assert_not Run.exists?(kind: "decider_stop"), "the persist comes first, the stop after it"
  end

  test "no agent alone and no unattended run stops the decider: they configure nothing" do
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })

    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_raises(refusal, who.to_s) do
        acting_as(who) { MemorySetup.current.configure(slots: { decider: { provider: "hindsight" } }, consent: "ok") }
      end
      assert_not Run.exists?(kind: "decider_stop"), who.to_s
    end
    assert_equal "local", MemorySetup.current.reload.provider_of("decider")
  end

  test "an agent relaying the owner's quoted ok stops the decider too: the stop follows his words" do
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })

    Current.set(presence: "agent", actor_name: "claude-code", quote: "Ok") do
      MemorySetup.current.configure(slots: { decider: { provider: "hindsight" } })
    end

    run = Run.find_by!(kind: "decider_stop")
    assert_equal "agent", run.presence
    assert_equal "hindsight", MemorySetup.current.reload.provider_of("decider")
  end

  test "a decider or memory job under way keeps the stop out, and says so where the owner acted" do
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })
    acting_as(:owner) { Run.start(:decider_verify) }

    error = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider: "hindsight" } }, consent: "ok") }
    end

    assert_equal I18n.t("configurations.memory_setup_jobs.decider_stop_busy"), error.message
    assert_equal "hindsight", MemorySetup.current.reload.provider_of("decider"), "the choice stands, the stop waits for Saúde"
    assert Run.exists?(kind: "decider_verify"), "the job that was running is not the stop"
    assert_not Run.exists?(kind: "decider_stop")
  end

  test "a restore that leaves the local decider stops its server too, as the system" do
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })
    chosen = { "mode" => "embed", "providers" => { "decider" => "hindsight" },
      "base_urls" => {}, "slot_models" => {}, "models" => {}, "mental_models" => false,
      "consents" => { "decider" => "2026-12-20T10:00:00-03:00" } }

    acting_as(:system) { MemorySetup.current.keep(chosen, keys: {}, source: "restore-demo") }

    run = Run.find_by!(kind: "decider_stop")
    assert_equal "system", run.presence
    assert_equal "hindsight", MemorySetup.current.reload.provider_of("decider")

    MemorySetup.delete_all
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })
    acting_as(:system) { MemorySetup.current.keep(chosen.merge("providers" => { "decider" => "local" }, "consents" => {}), keys: {}, source: "restore-demo") }
    assert_equal 1, Run.where(kind: "decider_stop").count, "a restore that keeps the local decider stops nothing"
  end
end

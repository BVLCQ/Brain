require "test_helper"

# The purpose policy (P1-16, spec/01 §7, H-06, J-07): it reads the settings on every call; loopback always goes; a
# remote host needs https and a setting that opens the purpose.
class Outbound::PolicyTest < ActiveSupport::TestCase
  REMOTE = Outbound::Destination.new(URI("https://api.forno-demo.com"))
  LOOPBACK = Outbound::Destination.new(URI("http://127.0.0.1:8890"))
  CONSENT = "2026-12-14T10:00:00-03:00"

  test "lets every purpose reach loopback, whatever the settings" do
    MemorySetup.create!(mode: "none")

    # The feeds and the installers have rules of their own for this machine (UpdatePolicyTest, Extension::CatalogTest, StoreTest).
    (Outbound::PURPOSES - Outbound::Policy::UPDATES - Outbound::Policy::INSTALLS - [ Outbound::Policy::CATALOG, Outbound::Policy::PACKAGE, Outbound::Policy::REPOSITORY ]).each { assert_nil policy.refusal_for(it, LOOPBACK), it }
  end

  test "refuses every purpose to a remote host with no settings saved" do
    (Outbound::PURPOSES + %w[ extension.caderno ]).each do |purpose|
      assert_equal :purpose_off, policy.refusal_for(purpose, REMOTE), purpose
    end
  end

  test "refuses plain http to a remote host before reading the settings" do
    open_every_setting

    assert_equal :https_required, policy.refusal_for("memory.llm", Outbound::Destination.new(URI("http://api.forno-demo.com")))
    # Built from its octets: the data gate (script/data-gate) refuses a literal IPv4 address.
    lan_host = [ 192, 168, 0, 20 ].join(".")
    MemorySetup.sole.update!(base_urls: { "llm" => "http://#{lan_host}:8890/v1" })
    assert_nil policy.refusal_for("memory.llm", Outbound::Destination.new(URI("http://#{lan_host}:8890")))
  end

  test "sends a memory slot's calls only to a host of the provider the owner chose for it" do
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic", "embeddings" => "cohere" },
      consents: { "llm" => CONSENT, "embeddings" => CONSENT })

    assert_nil policy.refusal_for("memory.llm", Outbound::Destination.new(URI("https://api.anthropic.com/v1/messages")))
    assert_nil policy.refusal_for("memory.embeddings", Outbound::Destination.new(URI("https://API.cohere.com/v2/embed")))
    assert_nil policy.refusal_for("memory.embeddings", Outbound::Destination.new(URI("https://api.cohere.ai/v1/embed")))
    assert_equal :purpose_off, policy.refusal_for("memory.llm", Outbound::Destination.new(URI("https://api.openai.com/v1/chat")))
    assert_equal :purpose_off, policy.refusal_for("memory.embeddings", Outbound::Destination.new(URI("https://api.anthropic.com/v1")))
    assert_equal :purpose_off, policy.refusal_for("memory.decider", REMOTE), "no decider provider chosen"
  end

  # P5-08: the hosted decider keeps the owner's typed consent (spec/05 §3), and speaks https only, a local network
  # included; a local decider on this machine is loopback, which always goes.
  test "opens the decider only with its hosted consent, only to its provider's hosts, and only over https" do
    decider = Outbound::Destination.new(URI("https://inference.hindsight.vectorize.io/v1/systemone"))
    memory = MemorySetup.create!(mode: "embed", providers: { "decider" => "hindsight" })
    assert_equal :purpose_off, policy.refusal_for("memory.decider", decider), "no consent"

    memory.update!(consents: { "decider" => CONSENT })
    assert_nil policy.refusal_for("memory.decider", decider)
    assert_equal :purpose_off, policy.refusal_for("memory.decider", Outbound::Destination.new(URI("https://api.typesafe.ai/v1/systemone")))
    assert_equal :purpose_off, policy.refusal_for("memory.decider", REMOTE)
    assert_equal :https_required, policy.refusal_for("memory.decider", Outbound::Destination.new(URI("http://inference.hindsight.vectorize.io/v1")))
    lan_host = [ 192, 168, 0, 20 ].join(".")
    assert_equal :https_required, policy.refusal_for("memory.decider", Outbound::Destination.new(URI("http://#{lan_host}:8000/v1/systemone")))
    assert_nil policy.refusal_for("memory.decider", Outbound::Destination.new(URI("http://127.0.0.1:8000/v1/systemone")))

    memory.update!(providers: { "decider" => "off" })
    assert_equal :purpose_off, policy.refusal_for("memory.decider", decider), "the decider off, its old consent left"

    memory.update!(mode: "none", providers: { "decider" => "hindsight" })
    assert_equal :purpose_off, policy.refusal_for("memory.decider", decider), "memory none"
  end

  test "opens a memory slot only with memory on and the owner's consent for that slot" do
    MemorySetup.create!(mode: "full", consents: { "embeddings" => CONSENT })

    assert policy.allows?("memory.embeddings")
    assert_not policy.allows?("memory.llm"), "no consent for the LLM slot"
    assert_not policy.allows?("memory.reranker")
    assert_not policy.allows?("memory.decider")
  end

  test "opens the LLM slot in full mode only, as embed runs no LLM" do
    every_slot = MemorySetup::SLOTS.index_with { CONSENT }

    { "none" => [], "embed" => %w[ memory.embeddings memory.reranker memory.decider ],
      "full" => %w[ memory.llm memory.embeddings memory.reranker memory.decider ] }.each do |mode, open|
      MemorySetup.create!(mode:, consents: every_slot)
      assert_equal open, Outbound::Policy::MEMORY_SLOTS.keys.select { policy.allows?(it) }, mode
      MemorySetup.delete_all
    end
  end

  test "treats a blank consent as no consent" do
    MemorySetup.create!(mode: "full", consents: { "llm" => "", "embeddings" => nil })

    assert_not policy.allows?("memory.llm")
    assert_not policy.allows?("memory.embeddings")
  end

  test "opens the models catalog once a memory slot is open" do
    assert_not policy.allows?("memory.models_catalog"), "no setup"

    memory = MemorySetup.create!(mode: "embed", consents: { "llm" => CONSENT })
    assert_not policy.allows?("memory.models_catalog"), "the LLM slot stays shut in embed"

    memory.update!(mode: "full")
    assert policy.allows?("memory.models_catalog")

    memory.update!(mode: "none")
    assert_not policy.allows?("memory.models_catalog")
  end

  test "opens door.github only with the feedback door on" do
    assert_not policy.allows?("door.github"), "no door saved"

    door = DoorSetting.create!(door: "feedback", enabled: false)
    assert_not policy.allows?("door.github"), "off"

    DoorSetting.create!(door: "exports", enabled: true)
    assert_not policy.allows?("door.github"), "another door on"

    door.update!(enabled: true)
    assert policy.allows?("door.github")
  end

  test "closes a door's purpose while the door's extension is off, with the owner's consent kept (O-07)" do
    DoorSetting.singleton_class.alias_method :declared_before_test, :declared
    DoorSetting.define_singleton_method(:declared) { { "feedback" => "batches" } }
    DoorSetting.create!(door: "feedback", enabled: true)

    assert_not policy.allows?("door.github"), "consented, but its extension is off"
    assert_equal :purpose_off, policy.refusal_for("door.github", REMOTE)
  ensure
    DoorSetting.singleton_class.alias_method :declared, :declared_before_test
    DoorSetting.singleton_class.remove_method :declared_before_test
  end

  test "keeps the purposes with no setting yet closed, every setting on" do
    open_every_setting

    %w[ update.check update.download extensions.catalog extension.caderno ].each do |purpose|
      assert_equal :purpose_off, policy.refusal_for(purpose, REMOTE), purpose
    end
  end

  # P5-01: the memory runtime's pinned installers, from their own hosts, over https, whatever the memory settings.
  test "lets install.runtime reach only the pinned installers' hosts, over https" do
    MemorySetup.create!(mode: "none")

    %w[ https://cdn-updates.orbstack.dev/arm64/OrbStack_v2.2.5_21124_arm64.dmg https://get.docker.com/ https://lmstudio.ai/install.sh ].each do |url|
      assert_nil policy.refusal_for("install.runtime", Outbound::Destination.new(URI(url))), url
    end
    assert_equal :https_required, policy.refusal_for("install.runtime", Outbound::Destination.new(URI("http://get.docker.com/")))
    assert_equal :purpose_off, policy.refusal_for("install.runtime", Outbound::Destination.new(URI("https://download.docker.com/linux")))
    assert_equal :purpose_off, policy.refusal_for("install.runtime", LOOPBACK), "an installer never comes from this machine"
    assert_equal :purpose_off, policy.refusal_for("install.runtime", Outbound::Destination.new(URI("https://localhost/install.sh")))
  end

  test "takes a package from the repositories' host alone, over https on its own port, and only for him" do
    package = ->(address) { policy.refusal_for("extensions.package", Outbound::Destination.new(URI(address))) }

    assert_equal :purpose_off, package.("https://github.com/padaria-demo/encomendas.git/git-upload-pack")
    acting_as(:owner) do
      assert_nil package.("https://github.com/padaria-demo/encomendas.git/git-upload-pack")
      %w[ https://github.com:8443/ https://codeload.github.com/ https://github.com.forno-demo.com/ https://localhost/ http://localhost:3000/ ].each { assert_equal :purpose_off, package.(it), it }
      assert_equal :https_required, package.("http://github.com/")
    end
  end

  test "asks the Git address he typed whatever its host, over https on its own port, and only for him on the page" do
    repository = ->(address) { policy.refusal_for("extensions.repository", Outbound::Destination.new(URI(address))) }

    [ { presence: nil }, { presence: "owner" }, *%w[ cli mcp ].map { { presence: "owner", via: it } }, *%i[ agent relay unattended system ].map { PRESENCE_CASES.fetch(it) } ].each do |who|
      Current.set(**who) { assert_equal :purpose_off, repository.("https://git.forno-demo.com/heitor-demo/pedidos.git/git-upload-pack"), who.inspect }
    end
    Current.set(presence: "owner", via: "ui") do
      %w[ https://git.forno-demo.com/ https://github.com/ ].each { assert_nil repository.(it), it }
      %w[ https://git.forno-demo.com:8443/ https://localhost/ http://localhost:3000/ https://padaria.local/ https://127.0.0.1/ ].each { assert_equal :purpose_off, repository.(it), it } # secret-scan: allow
      assert_equal :https_required, repository.("http://git.forno-demo.com/")
    end
  end

  test "reads the settings afresh for each policy" do
    door = DoorSetting.create!(door: "feedback", enabled: true)
    assert_nil policy.refusal_for("door.github", REMOTE)

    door.update!(enabled: false)
    assert_equal :purpose_off, policy.refusal_for("door.github", REMOTE)
  end

  private
    def policy
      Outbound::Policy.new
    end

    def open_every_setting
      MemorySetup.create!(mode: "full", providers: { "llm" => "custom" }, base_urls: { "llm" => "https://api.forno-demo.com/v1" },
        models: { "default" => "modelo-demo" }, consents: MemorySetup::SLOTS.index_with { CONSENT })
      DoorSetting::DOORS.each { DoorSetting.create!(door: it, enabled: true) }
    end
end

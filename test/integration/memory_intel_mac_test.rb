require "test_helper"

# Memória on an Intel Mac, on its two screens and by its commands (P5-12, spec/05 §3): what is offered, what is off and says why, and
# the one sentence that the page, the CLI's JSON and MCP answer to whoever asks for local vectors. The processor is a fake one.
class MemoryIntelMacTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, SetupMemory, McpCalls

  setup :let_agents_bring_all

  REASON = I18n.t("memory.runtime.problems.embeddings_unsupported")
  KEY = "chave-vetores-demo-0071".freeze # secret-scan: allow
  SCREENS = { "setup" => PATH, "Configurações" => "/configuracoes/memoria" }.freeze

  setup do
    host! "127.0.0.1:3000"
    @memory_machine.platform_kind = "intel_mac"
    get dev_session_path
  end

  test "offers no memory and the cloud's vectors, with the local ones in their place, off, and why" do
    SCREENS.each do |name, path|
      on("intel_mac") { get path }
      assert_response :success
      assert_select "[data-memory-mode]", count: 3
      assert_select "[data-memory-mode=embed]" do
        assert_select "button[data-memory-local=off][type=button][aria-disabled=true]", text: "Vetores neste computador" do |button|
          assert_nil button.first["disabled"], "a screen reader stops at it"
          assert_equal REASON, css_select("##{button.first["aria-describedby"]}").sole.text, name
        end
        assert_select "form[data-memory-embed-form]", count: 1
        assert_select "p", text: I18n.t("memory_setup.leaving.modes.embed.unchosen")
      end
      assert_select "[data-memory-mode=embed] > form", count: 0, message: "#{name}: no press turns the local ones on"
      assert_select "[data-memory-mode=full] select[name=embeddings_provider]", count: 1
      assert_select "input[type=password][name=embeddings_secret]", count: 2
      css_select("select[name=embeddings_provider]").each { assert_choices it }
      assert_select "[data-memory-unsupported]", count: 0
      assert_select "body", text: /LM Studio, bge-m3/, count: 0
      assert_whole_page
    end

    on("intel_mac") { get PATH }
    assert_select "[data-memory-unchosen]", text: I18n.t("setup.memory.choose_cloud")
    on("intel_mac") { get SCREENS["Configurações"] }
    assert_select "[data-memory-mode=none] .badge", text: "atual"
    assert_choices css_select("[data-memory-provider-form=embeddings] select").sole
    assert_equal I18n.t("memory.runtime.failures.decider_unsupported"), css_select("#memory-local-decider").sole.text
  end

  test "draws nothing of it on another machine, nor on a Mac that does not say what it has" do
    SCREENS.each_value do |path|
      pages = [ Brain::Platform.new("apple_silicon"), Brain::Platform.new("linux"), Brain::Platform.new("wsl2"), Brain::Platform.new("intel_mac", told: false) ].map do |platform|
        on(platform) { get path }
        assert_select "[data-memory-local], [data-memory-embed], [data-memory-unsupported], [id^=memory-local], [name^=embeddings_], option[disabled]", count: 0
        assert_select "[data-memory-mode=embed] [data-command=memory-mode], [data-memory-mode=embed] .badge"
        css_select("[data-memory-modes], #memory-slots").map { it.to_s.gsub(/value="[^"]{40,}"/, "") }
      end
      assert_equal 1, pages.uniq.size
    end
  end

  test "turns embed on with a cloud's vectors in one act, from the setup, and installs nothing of it alone" do
    on("intel_mac") do
      patch settings_memory_mode_path, params: { mode: "embed", embeddings_provider: "openai", embeddings_secret: KEY, return_to: PATH }
      assert_redirected_to PATH
      assert_match(/Memória no modo embed\. Sai texto desta máquina para openai\. Escolher não instala nada/, flash[:notice])
      assert_equal [ "embed", "openai", KEY ], [ MemorySetup.current.mode, MemorySetup.current.provider_of("embeddings"), Credential.find_by!(key: "memory.embeddings").value ]
      assert MemorySetup.current.consents["embeddings"].present?

      get PATH
      assert_select "[data-memory-install=waiting] [data-command=setup-memory-install]"
      assert_select "[data-memory-embed]", count: 0
      assert_select "[data-memory-local=off]", count: 1
      assert_whole_page
      assert_no_match KEY, response.body + Event.last(5).map { it.particulars.to_json }.join
    end
  end

  test "turns full on with both providers, in one act" do
    on("intel_mac") do
      patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: "chave-llm-demo-0072", embeddings_provider: "cohere", embeddings_secret: KEY } # secret-scan: allow
      assert_redirected_to settings_memory_path
      assert_equal %w[ full anthropic cohere ], MemorySetup.current.then { [ it.mode, it.provider_of("llm"), it.provider_of("embeddings") ] }
      assert_equal "memory_apply", Run.last.kind
    end
  end

  test "answers the page, the CLI's face and MCP with the same sentence, and saves nothing" do
    asks = { "mode" => { mode: "embed" }, "provider" => { slot: "embeddings", provider: "local" } }
    on("intel_mac") do
      asks.each do |command, body|
        patch public_send("settings_memory_#{command}_path"), params: { **body, return_to: PATH }
        follow_redirect! if response.redirect?
        assert_includes CGI.unescapeHTML(response.body), REASON, command

        patch public_send("settings_memory_#{command}_path", format: :json), params: body.to_json, headers: { "Content-Type" => "application/json" }
        assert_response :unprocessable_entity
        assert_includes response.parsed_body.to_json, REASON.to_json[1..-2], command
      end

      token = mcp_token(:relay)
      asks.each do |command, body|
        answer, failed = mcp_call("brain_memory", { action: "#{command}_set", params: body, quote: "liga a memória aqui" }, token:)
        assert failed, command
        assert_includes answer.to_json, REASON.to_json[1..-2], command
      end
    end

    assert_not MemorySetup.exists?
    assert_empty Run.where("kind LIKE 'memory_%'")
  end

  test "tells a restored Brain what he can do, on every page that speaks of memory, and loses nothing" do
    MemorySetup.create!(mode: "embed", providers: { "llm" => "openai" })
    memory_run(:failed)
    on("intel_mac") do
      SCREENS.each_value do |path|
        get path
        assert_select "[data-memory-unsupported][role=status]", text: "#{REASON} #{I18n.t("configurations.memory.mode.unsupported")}"
        assert_select "[data-memory-embed-form]", count: 1
        assert_select "[data-command=memory-slot-test], [data-command=setup-memory-install], [data-command=run-retry]", count: 0
        assert_whole_page
      end
      get PATH
      assert_select "[data-memory-install=unsupported]"
      post PATH
      assert_response :unprocessable_entity
      assert_select "#memory-missing", text: I18n.t("setup.memory.missing.unsupported")
      post "#{PATH}/instalacao"
      assert_equal REASON, flash[:alert]
      get settings_memory_server_path(format: :json)
      assert_equal "os vetores escolhidos não rodam neste Mac; veja “Modo”", response.parsed_body["summary"]
      get root_path
      assert_select "aside", text: /memória parada neste Mac/
      assert_select "aside", text: /memória ligada/, count: 0
      get "/configuracao/pronto"
      assert_includes response.body, "A escolhida não roda neste Mac, que tem processador Intel."
      get settings_path
      assert_includes CGI.unescapeHTML(response.body), REASON

      # What is not of memory's vectors is saved, and no job is started for it.
      assert_no_difference(-> { Run.count }) { patch settings_memory_provider_path, params: { slot: "reranker", provider: "cohere" } }
      assert_includes flash[:notice], REASON
      patch settings_memory_mode_path, params: { mode: "none", return_to: PATH }
      assert_equal "none", MemorySetup.current.mode
      assert_equal %w[ openai cohere ], MemorySetup.current.then { [ it.provider_of("llm"), it.provider_of("reranker") ] }
    end
    assert_empty @memory_machine.calls
  end

  # The server a restore found here holds the old key: the new one is kept, and goes there with the choice he makes next.
  test "keeps a key pasted over a restored choice, starts no job for it and says why" do
    acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { llm: { provider: "anthropic", key: "chave-llm-demo-0121" } }) } # secret-scan: allow
    server_started
    Memory::EnvFile.new.write
    assert Memory::EnvFile.new.holds_key_of?("llm")

    on("intel_mac") do
      assert_no_difference(-> { Run.count }) { patch settings_memory_key_path("llm"), params: { credential: { secret: "chave-llm-demo-0122" } } } # secret-scan: allow
      assert_response :see_other
      assert_equal [ "Chave do modelo de IA definida.", REASON ].join(" "), flash[:notice]
      assert_nil flash[:alert]
    end
    assert_equal "chave-llm-demo-0122", Credential.find_by!(key: "memory.llm").value
  end

  private
    def on(machine)
      just = ActiveSupport::IsolatedExecutionState[:brain_platform]
      ActiveSupport::IsolatedExecutionState[:brain_platform] = machine.is_a?(String) ? Brain::Platform.new(machine) : machine
      yield
    ensure
      ActiveSupport::IsolatedExecutionState[:brain_platform] = just
    end

    # The clouds can be chosen; the local one is there, cannot, and is not what stands chosen; and the reason is read with the field.
    def assert_choices(select)
      assert_equal %w[ local ], select.css("option[disabled]").pluck("value")
      assert_equal %w[ fireworks openai cohere ], select.css("option:not([disabled])").pluck("value") - [ "", "custom" ]
      assert_empty select.css("option[selected]").pluck("value").compact_blank
      assert select.has_attribute?("required")
      assert_equal REASON, css_select("##{select["aria-describedby"]}").sole.text
      css_select("[name=embeddings_secret]").each { assert_equal "Chave do provedor dos vetores", it["aria-label"] }
    end

    def assert_whole_page
      assert_no_broken_text
      ids = css_select("[id]").pluck("id")
      assert_equal ids.uniq, ids
    end
end

require "test_helper"
require "support/switching"
require "support/broken_providers"
require "support/route_pages"

# The extension that gives the memory may be anybody's: its class may not be there, lack a library it asks for only when it is called, or answer
# something else. No page of Brain fails for it, and Memória, which says so and leads out of it, least of all (P10-01a).
class BrokenMemoryProviderTest < ActionDispatch::IntegrationTest
  include BrokenProviders, McpCalls

  READS = %i[ settings_memory_status_path settings_memory_banks_path settings_memory_server_path settings_memory_cost_path
    settings_memory_rebuild_path settings_memory_recall_test_path ].freeze

  setup { get dev_session_path }

  %w[ embed full ].each do |mode|
    test "opens Memória and says the extension is not here, with the way to Extensões, in #{mode}" do
      with_provider("Soro::Sumiu", mode:) do
        get settings_memory_path

        assert_response :success
        assert_select "[data-memory-broken]", text: /#{Regexp.escape I18n.t("configurations.memory.broken.title")}/ do
          assert_select "a[href=?]", settings_extensions_path, text: I18n.t("configurations.memory.broken.open")
        end
        assert_select "[data-memory-tile=broken]", 2
        assert_select "[data-memory-modes]"
        assert_select "turbo-frame[src^='#{settings_memory_path}']", 0, "nothing on the page asks it"

        get settings_extensions_path
        assert_response :success
        get root_path
        assert_response :success
      end
    end
  end

  LOADED.each do |provider|
    test "opens Memória and each of its reads over an extension that fails when it is called: #{provider}" do
      with_provider(provider) do
        get settings_memory_path
        assert_response :success
        assert_select "[data-memory-broken]", 0

        READS.each do |path|
          get public_send(path)
          assert_response :success, path
          get public_send(path, format: :json)
          assert_response :success, path
        end

        get settings_memory_server_path(format: :json)
        assert_equal [ provider == "Soro::Torto" ? "up" : "down", nil ], response.parsed_body["data"].values_at("state", "version")
        get settings_memory_banks_path(format: :json)
        assert_empty response.parsed_body.dig("data", "facts")
      end
    end

    test "answers a question, a dossier and the hook from the records alone over it: #{provider}" do
      with_provider(provider) do
        get memory_recall_path(format: :json), params: { question: "quanto tempo leva a fermentação natural da massa?" }
        assert_response :success
        assert_equal provider.in?(%w[ Soro::Mudo Soro::Torto ]) ? "empty" : "unavailable", response.parsed_body.dig("data", "legs", "memory")

        get memory_dossier_path(format: :json), params: { ref: "marina-demo" }
        assert_response :success
        post conversations_path, params: { question: "o que está atrasado?" }
        assert_response :redirect
        post recall_hook_path, params: { prompt: "o que está atrasado?" }.to_json, headers: mcp_headers(mcp_token(:read))
        assert_response :success
      end
    end
  end

  test "opens every page of Brain over an extension that fails when it is called" do
    with_provider("Soro::Emperrado") do
      RoutePages.all.each do |path|
        get path
        assert_operator response.status, :<, 500, path
      end
    end
  end

  test "says on the server's card that it is the extension that fails, and reports its own error" do
    with_provider("Soro::Errado") do
      reports = capture_error_reports(NoMethodError) { get settings_memory_server_path }
      assert_select "*", text: /#{Regexp.escape I18n.t("memory.provider.broken", extension: "soro")}/
      assert_equal [ [ true, { extension: "soro", call: :check } ] ], reports.map { [ it.handled, it.context.slice(:extension, :call) ] }.uniq
      assert_match "fatiar", reports.first.error.message
    end
  end

  test "says nothing of it with the memory off, when nobody asks it anything" do
    with_provider("Soro::Sumiu", mode: "none") do
      [ settings_memory_path, *READS.map { public_send(it) } ].each do |path|
        get path
        assert_response :success, path
        assert_select "[data-memory-broken]", 0
      end
    end
  end

  test "says so on the setup's step, where nothing can be installed with it, and lets him choose to have none" do
    with_provider("Soro::Sumiu", mode: "embed") do
      get "/configuracao/memoria"
      assert_response :success
      assert_select "[data-memory-broken] a[href=?]", settings_extensions_path
      assert_select "[data-memory-mode=none] button"
      assert_select "[data-memory-install], [data-command=setup-memory-install]", 0

      post "/configuracao/memoria"
      assert_response :unprocessable_content
      assert_select "#memory-missing", text: "Escolha “nenhuma”, ou pule este passo"

      patch settings_memory_mode_path, params: { mode: "none", return_to: "/configuracao/memoria" }
      get "/configuracao/memoria"
      assert_select "[data-memory-broken]", 0
      assert_select "[data-memory-install=off]"
    end
  end

  test "keeps the install's own card on the setup's step while its job is at work" do
    with_provider("Soro::Sumiu", mode: "embed") do
      acting_as(:owner) { Setup.new.memory.install }
      get "/configuracao/memoria"
      assert_select "[data-memory-broken]"
      assert_select "[data-memory-install=under_way]"
    end
  end

  test "warns on Saúde, whatever the server answered, and leads to Extensões" do
    Memory::Runtime::State.new(Memory::Runtime.machine.data_dir).update(watch: { "checked_at" => Time.current.iso8601 })
    assert_equal "ok", Health::Checks.memory.level, "over the extension that works"

    with_provider("Soro::Sumiu") do
      finding = Health::Checks.memory
      assert_equal [ "aviso", "broken", "extensions" ], [ finding.level, finding.reason.to_s, finding.link ]
      get settings_health_path
      assert_select "main *", text: finding.cause

      MemorySetup.current.update!(mode: "none")
      assert_equal "off", Health::Checks.memory.reason.to_s, "nobody asks it anything"
    end
  end

  test "says on every page's foot and on Visão geral that the memory is stopped, asking the extension nothing" do
    with_provider("Soro::Sumiu", mode: "embed") do
      get root_path
      assert_select "[data-status=memory]", text: "memória: extensão com erro"
      assert_select "[data-status=memory] .status-warning"
      line = Configurations::Overview.new.lines.find { it.setting.key == "memory" }
      assert_equal [ "aviso", "memória embed · parada: a extensão que a dá não está funcionando" ], [ line.level, line.summary ]

      MemorySetup.current.update!(mode: "none")
      get root_path
      assert_select "[data-status=memory]", text: "memória desligada"
    end
  end

  test "keeps saying on the foot that the memory is on over an extension that loads, whatever it does when asked" do
    Memory::Runtime.new.state.update(watch: { "checked_at" => Time.current.iso8601 })
    with_provider("Soro::Emperrado") do
      assert_empty(capture_error_reports(LoadError) { get root_path })
      assert_select "[data-status=memory]", text: "memória ligada"
    end
  end

  test "refuses each read of the memory in words, and reports the extension's error once" do
    with_provider("Soro::Sumiu", mode: "full") do
      READS.each do |path|
        reports = capture_error_reports(NameError) do
          get public_send(path, format: :json)
          assert_response :unprocessable_content, path
          assert_equal I18n.t("configurations.memory.broken.text"), response.parsed_body.dig("error", "message"), path
          get public_send(path)
          assert_includes [ 303, 422 ], response.status, path
        end
        assert_equal [ true, true ], reports.map(&:handled), path
      end
    end
  end

  test "says nothing of it over an extension that works, one that is off, and a server that is down" do
    [ -> { turn_on "hindsight" }, -> { turn_off "hindsight" } ].each do |switched|
      switched.()
      get settings_memory_path
      assert_response :success
      assert_select "[data-memory-broken]", 0
      assert_select "turbo-frame#memory_servidor[src]"
    end
  end
end

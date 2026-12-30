require "test_helper"
require "support/switching"

# The extension that gives the memory may be anybody's, and its class may not be there (`Soro::Sumiu`) or lack a library that
# it asks for only when it is called: Memória, which says so and leads out of it, must open all the same (P10-01a).
class BrokenMemoryProviderTest < ActionDispatch::IntegrationTest
  module ::Soro
    class Emperrado
      def self.respond_to?(name, all = false) = Memory::Provider::QUESTIONS.include?(name.to_sym) ? raise(LoadError, "cannot load such file -- soro") : super
    end
  end

  READS = %i[ settings_memory_status_path settings_memory_banks_path settings_memory_server_path settings_memory_cost_path
    settings_memory_rebuild_path settings_memory_recall_test_path ].freeze

  setup { get dev_session_path }

  %w[ Soro::Sumiu Soro::Emperrado ].product(%w[ embed full ]).each do |provider, mode|
    test "opens Memória and says the extension does not work, with the way to Extensões: #{provider} in #{mode}" do
      with_provider(provider, mode:) do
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

  test "says nothing of it with the memory off, when nobody asks it anything" do
    with_provider("Soro::Sumiu", mode: "none") do
      [ settings_memory_path, *READS.map { public_send(it) } ].each do |path|
        get path
        assert_response :success, path
        assert_select "[data-memory-broken]", 0
      end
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

  private
    def with_provider(name, mode:)
      official = Switching.instance_method(:use_memory_of).bind_call(self, name)
      MemorySetup.current.update!(mode:)
      yield
    ensure
      Brain::Extensions.registry = official
    end
end

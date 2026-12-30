require "test_helper"

# The memory bank's settings by mode (P5-13, spec/05 §2), as Brain 2 asked for them: made with the bank or changed on one that is
# there, both ways, whoever set what it has, and read back, since a server may answer yes and keep its own.
class Hindsight::BankSettingsTest < ActiveSupport::TestCase
  CONFIG = "http://127.0.0.1:8890/v1/default/banks/brain/config"

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
  end

  test "makes and changes the bank both ways, sending nothing when it has them already" do
    [ [ "full", "custom", true ], [ "embed", "chunks", false ], [ "full", "custom", true ] ].each do |mode, extraction, observing|
      WebMock.reset_executed_requests!
      2.times { assert Hindsight::Provider.settle_bank(mode) }

      assert_equal [ extraction, observing, observing ], config.values_at("retain_extraction_mode", "enable_observations", "enable_auto_consolidation"), mode
      assert_requested :patch, CONFIG, times: 1
    end

    assert_equal Hindsight::BankSettings::RETAIN_MISSION, config["retain_mission"]
    assert_equal Hindsight::BankSettings::OBSERVATIONS_MISSION, config["observations_mission"]
  end

  test "asks nothing of a bank made for embed before there were settings by mode" do
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno", content: "o forno a lenha") ], bank: "memory")
    WebMock.reset_executed_requests!

    assert Hindsight::Provider.settle_bank("embed")
    assert_not_requested :patch, CONFIG
  end

  test "holds the LLM's consolidation back when told to, and sets it on after" do
    Hindsight::Provider.settle_bank("full", consolidate: false)
    assert_equal [ "custom", false, false ], config.values_at("retain_extraction_mode", "enable_observations", "enable_auto_consolidation")

    Hindsight::Provider.settle_bank("full")
    assert_equal [ true, true ], config.values_at("enable_observations", "enable_auto_consolidation")
  end

  test "takes over what somebody else set on the bank" do
    Hindsight::Provider.settle_bank("full")
    config.merge!("retain_custom_instructions" => "Write in English.", "enable_observations" => false)
    Hindsight::Provider.settle_bank("full")

    assert_equal [ Hindsight::BankSettings::INSTRUCTIONS, true ], config.values_at("retain_custom_instructions", "enable_observations")
  end

  test "raises in words when the server refuses the settings, ignores them or does not answer" do
    @fake.refusing_settings = true
    assert_match "HTTP 422", unavailable
    @fake.refusing_settings = false
    @fake.ignoring_settings = true
    assert_equal I18n.t("hindsight.settings.ignored"), unavailable
    stub_request(:any, FakeHindsight::ROOT).to_timeout
    assert_kind_of String, unavailable
    assert_raises(KeyError) { Hindsight::Provider.settle_bank("none") }
  end

  # H-06: his own name, and anybody's, stays out of the instructions the server keeps.
  test "names nobody in what it tells the LLM" do
    words = Hindsight::BankSettings::MODES.values.flat_map { it[:updates].values.grep(String) }.join(" ")
    assert_empty Person.pluck(:name).select { words.include?(it) }
  end

  private
    def config = @fake.banks.dig("brain", :config)

    def unavailable = assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.settle_bank("full") }.message
end

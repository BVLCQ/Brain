require "test_helper"

# Which browser the owner is in (P8-04g): it chooses the words of "Instalar como app", so a browser Brain does not know gets
# the general ones, never another browser's.
class BrowserNameTest < ActiveSupport::TestCase
  MAC = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"
  CHROMIUM = "#{MAC} AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36"

  test "names each browser by its user agent" do
    {
      CHROMIUM => "chrome",
      "#{CHROMIUM} Edg/143.0.0.0" => "edge",
      "#{MAC} AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15" => "safari",
      "Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0" => "firefox",
      "#{CHROMIUM} OPR/124.0.0.0" => nil,
      "#{MAC} AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/143.0 Safari/604.1" => nil,
      "Chrome" => nil, "\xFF" => nil, "" => nil, nil => nil
    }.each { |agent, key| key.nil? ? assert_nil(named(agent), agent.inspect) : assert_equal(key, named(agent), agent) }
  end

  test "believes the brands over a user agent that says Chrome" do
    assert_equal "chrome", named(CHROMIUM, %("Google Chrome";v="143", "Chromium";v="143", "Not A_Brand";v="24"))
    assert_equal "edge", named(CHROMIUM, %("Chromium";v="143", "Microsoft Edge";v="143", "Not A_Brand";v="24"))
    assert_nil named(CHROMIUM, %("Brave";v="143", "Chromium";v="143", "Not A_Brand";v="24"))
  end

  test "lists the other browsers he may have, Safari only on a Mac" do
    assert_equal %w[ edge safari firefox ], BrowserName.new(agent: CHROMIUM).others
    windows = BrowserName.new(agent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0")
    assert_equal [ "windows", %w[ chrome edge ] ], [ windows.system, windows.others ]
    assert_equal "linux", BrowserName.new(agent: "Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0").system
    assert_equal [ "unknown", %w[ chrome edge firefox ] ], BrowserName.new(agent: nil).then { [ it.system, it.others ] }
  end

  private
    def named(agent, brands = nil)
      BrowserName.new(agent:, brands:).key
    end
end

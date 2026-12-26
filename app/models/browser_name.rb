# The browser and the system the owner is in, as his request names them: which way of installing Brain as an app to show
# him first (Q-12, P8-04g). It is a guess that only chooses words, so one it does not know is nil and gets the general way.
class BrowserName
  KNOWN = %w[ chrome edge safari firefox ].freeze

  # Chromium's browsers share one user agent, and Brave's says Chrome: the brands sent beside it tell it apart. Vivaldi sends
  # Chrome's brands too, unless its owner says otherwise, so it gets Chrome's words. HeadlessChrome is Chrome with no window.
  BRANDS = { "Microsoft Edge" => "edge", "Google Chrome" => "chrome", "HeadlessChrome" => "chrome" }.freeze

  def self.of(request)
    new(agent: request.user_agent, brands: request.headers["Sec-CH-UA"])
  end

  def initialize(agent:, brands: nil)
    @agent, @brands = agent.to_s.scrub, brands.to_s.scrub
  end

  def key
    if @brands.present?
      BRANDS.find { |brand, _| @brands.include?(%("#{brand}")) }&.last
    else
      named_by_agent
    end
  end

  def system
    case @agent
    when /Macintosh|Mac OS X/ then "mac"
    when /Windows/ then "windows"
    when /Linux|X11/ then "linux"
    else "unknown"
    end
  end

  # The words for installing in his browser, or in another one on the same system: Firefox installs only on Windows.
  def way(browser = key)
    browser == "firefox" ? "firefox.#{system}" : browser || "unknown"
  end

  # The other browsers he may have. Safari is only on a Mac.
  def others
    KNOWN - [ key ] - (system == "mac" ? [] : [ "safari" ])
  end

  private
    def named_by_agent
      case @agent
      when /Firefox\// then "firefox"
      when /Edg\// then "edge"
      when /OPR\/|Vivaldi\// then nil
      when /Chrome\// then "chrome"
      when /Version\/\S+ .*Safari\// then "safari"
      end
    end
end

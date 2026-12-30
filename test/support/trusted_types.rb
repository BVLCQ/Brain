# Lists every write of a plain string to a place that makes HTML of it (innerHTML, DOMParser…) that the system tests trip, and fails none of
# them: the test environment serves the report-only policy (TrustedTypesReportOnly, config/initializers/content_security_policy.rb), and a
# listener put in the browser by its driver keeps each violation until the test ends. The list, by the place and its line, is
# `tmp/trusted_types.json`. It is a floor: a second window's are not read. Ported from Fizzy's
# test/test_helpers/trusted_types_violations_test_helper.rb.
module TrustedTypes
  extend ActiveSupport::Concern

  LOG = Rails.root.join("tmp/trusted_types.jsonl")
  LIST = Rails.root.join("tmp/trusted_types.json")
  KEY = "trusted-types-violations"
  LISTENER = <<~JS.freeze
    addEventListener("securitypolicyviolation", ({ effectiveDirective, sample, sourceFile, lineNumber }) => {
      if (!effectiveDirective.includes("trusted-types")) return
      try {
        const kept = JSON.parse(sessionStorage.getItem("#{KEY}") || "[]")
        kept.push({ sink: sample.split("|")[0], source: sourceFile, line: lineNumber, page: location.pathname })
        sessionStorage.setItem("#{KEY}", JSON.stringify(kept))
      } catch {}
    }, true)
  JS
  DRAIN = <<~JS.freeze
    try {
      const kept = sessionStorage.getItem("#{KEY}")
      sessionStorage.removeItem("#{KEY}")
      return kept
    } catch { return null }
  JS

  # Each place once, with how often it wrote and on which pages. The port and the asset's digest change with every run.
  def self.list(violations)
    violations.group_by { [ it["sink"], "#{URI(it["source"].to_s).path.sub(/-\h{8,}(?=\.js\z)/, "")}:#{it["line"]}" ] }
      .map { |(sink, place), all| { sink:, place:, count: all.size, pages: all.map { it["page"] }.uniq.sort } }.sort_by { -it[:count] }
  end

  included do
    FileUtils.rm_f [ LOG, LIST ]
    Minitest.after_run { LIST.write JSON.pretty_generate(TrustedTypes.list(LOG.each_line.map { JSON.parse(it) })) if LOG.exist? }

    setup do
      browser = page.driver.browser
      browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: LISTENER) unless browser.instance_variable_get(:@trusted_types)
      browser.instance_variable_set(:@trusted_types, true)
    end
  end

  # Before Rails closes the page.
  def before_teardown
    kept = JSON.parse(page.execute_script(DRAIN) || "[]")
    LOG.open("a") { |file| file.write(kept.map { "#{it.to_json}\n" }.join) } if kept.any?
  rescue Selenium::WebDriver::Error::WebDriverError
    nil # the page is gone, or a dialog holds it: its violations are not in the list
  ensure
    super
  end
end

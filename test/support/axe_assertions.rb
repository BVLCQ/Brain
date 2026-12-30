# axe-core in system tests (docs/design/ui-style.md §8, E-19). The script (MPL-2.0) is the copy bundled in Deque's
# axe-core-api gem (Gemfile :test group, require: false); only its axe.min.js is used. It is injected through the
# driver, so no page ever loads it and the app's CSP never has to allow it.
module AxeAssertions
  WCAG_AA = %w[wcag2a wcag2aa wcag21a wcag21aa wcag22aa].freeze

  # The settle deadline (pitfall 30): the bound it guards is a loaded runner's stream confirm, visit fetch and morph
  # (#40, #22), the one live_updates_test's socket queues wait 10 for too. A flag that never clears waits this out
  # and fails, so the deadline stays strict.
  SETTLE_WAIT = 10

  # What the audit itself may take. It judges the page and not its speed, so it never runs on Capybara's own wait (#104).
  AUDIT_WAIT = 30

  RUN = <<~'JS'
    const done = arguments[arguments.length - 1]
    const html = document.documentElement
    // Turbo keeps <html> aria-busy while a navigation is in flight, and one may start between the settle wait above
    // and this audit: a card whose stream is heard after the wait asks for the page again, so the wait checks an
    // instant where the audit reads a window (#22). Watch the flag across the audit; back in Ruby, axe_violations
    // settles the page again afterwards, so the flag's own finding is dropped only when the watch really saw it pass
    // through and that settled assertion proved it cleared — a flag that never clears fails there instead.
    let busy = html.hasAttribute("aria-busy")
    const watcher = new MutationObserver(() => { if (html.hasAttribute("aria-busy")) busy = true })
    watcher.observe(html, { attributes: true, attributeFilter: [ "aria-busy" ] })
    axe.run(document, { runOnly: { type: "tag", values: arguments[0] }, resultTypes: [ "violations" ] })
      .then((results) => {
        watcher.disconnect()
        const violations = results.violations.flatMap((violation) => {
          const nodes = violation.nodes.filter((node) =>
            !(busy && violation.id === "aria-allowed-attr" && node.target.join(" ") === "html" &&
              `${violation.help}\n${node.failureSummary}`.includes("aria-busy")))
          return nodes.length
            ? [ `${violation.id} (${violation.impact}): ${violation.help}\n` +
                nodes.map((node) => `  ${node.target.join(" ")}: ${node.failureSummary}`).join("\n") ]
            : []
        })
        done({ busy, violations })
      })
      .catch((error) => done({ busy, violations: [ `axe failed: ${error}` ] }))
  JS

  def self.script
    @script ||= begin
      spec = Gem.loaded_specs["axe-core-api"] or
        raise "axe-core-api is not in the bundle; add it to the Gemfile's :test group and run bundle install"
      path = Pathname.new(spec.full_gem_path).join("node_modules/axe-core/axe.min.js")
      path.file? or raise "axe-core-api #{spec.version} ships no axe.min.js at #{path}; check the gem's layout"
      path.read
    end
  end

  def assert_no_axe_violations(tags: WCAG_AA)
    violations = axe_violations(tags:)

    assert_empty violations, "axe-core #{tags.join(', ')} on #{page.current_path}:\n#{violations.join("\n")}"
  end

  # The page's violations, each with its rule, impact and the elements that break them, once the page has settled
  # before the audit and again after it (#22): what axe read is what the page keeps.
  def axe_violations(tags: WCAG_AA)
    assert_page_settled
    page.execute_script(AxeAssertions.script) unless page.evaluate_script("typeof window.axe === 'object'")
    violations = using_wait_time(AUDIT_WAIT) { page.evaluate_async_script(RUN, tags) }["violations"]
    assert_page_settled
    violations
  end

  # The page as it stays, waited for on the DOM (#292, #22). A live job's card asks for the page again once its stream
  # first confirms (live_job), so a card still following waits for its stream; that refresh starts in the same task
  # that marks the stream connected, and Turbo marks <html> aria-busy until the morph renders, which axe would read.
  # Turbo asks for a refresh only 150 ms after it hears it: failure_trace marks <html> from then on.
  # The deadline sits above that bound (pitfall 30); a flag that never clears waits it out and fails here.
  def assert_page_settled
    assert_no_selector "[data-controller~=live-job][data-live-job-following-value=true] " \
      "turbo-cable-stream-source:not([connected])", visible: :all, wait: SETTLE_WAIT
    assert_no_selector "html[aria-busy], html[data-refresh-due]", visible: :all, wait: SETTLE_WAIT
    assert_nothing_moves
  end

  # Whether something of the page still moves. What moves with a scroll, or for ever, does not count.
  MOVING = <<~JS.squish
    document.getAnimations().some((it) => it.timeline === document.timeline && it.playState === "running" && it.effect.getComputedTiming().endTime !== Infinity)
  JS

  # Reduced motion leaves each element a transition of a moment, and one inside another ends after it: what a refresh has just drawn had for
  # axe the size and the colour it started from.
  def assert_nothing_moves
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + SETTLE_WAIT
    sleep 0.02 while (moving = page.evaluate_script(MOVING)) && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
    assert_not moving, "the page still moves"
  end
end

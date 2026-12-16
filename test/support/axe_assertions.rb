# axe-core in system tests (docs/design/ui-style.md §8, E-19). The script (MPL-2.0) is the copy bundled in Deque's
# axe-core-api gem (Gemfile :test group, require: false); only its axe.min.js is used. It is injected through the
# driver, so no page ever loads it and the app's CSP never has to allow it.
module AxeAssertions
  WCAG_AA = %w[wcag2a wcag2aa wcag21a wcag21aa wcag22aa].freeze

  RUN = <<~'JS'
    const done = arguments[arguments.length - 1]
    axe.run(document, { runOnly: { type: "tag", values: arguments[0] }, resultTypes: ["violations"] })
      .then((results) => done(results.violations.map((violation) =>
        `${violation.id} (${violation.impact}): ${violation.help}\n` +
        violation.nodes.map((node) => `  ${node.target.join(" ")}: ${node.failureSummary}`).join("\n"))))
      .catch((error) => done([`axe failed: ${error}`]))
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

  # The page's violations, each with its rule, impact and the elements that break it.
  def axe_violations(tags: WCAG_AA)
    page.execute_script(AxeAssertions.script) unless page.evaluate_script("typeof window.axe === 'object'")
    page.evaluate_async_script(RUN, tags)
  end
end

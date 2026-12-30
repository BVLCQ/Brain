require "test_helper"
require "yaml"
require "json"

# The clean-install jobs walk an installed Brain's pages (P8-08, P7-07b), and run on few of the PRs that change one: a page's name is not
# what an install is made of. So what the walks press and wait for is held here, on every PR: a name taken away is red where it was
# taken, and not in the next PR that happens to start the job. The walks are read from the script, and the names from the walks.
class InstallWalkTest < ActiveSupport::TestCase
  WORKFLOWS = %w[.forgejo/workflows/install.yml .github/workflows/install.yml].freeze
  WALKS = Rails.root.join("script/evidence/install-wizard").read.scan(/^ *(?:if ! )?browse (install-[\w-]+) /).flatten.uniq.to_h { |name|
    [ name, JSON.parse(Rails.root.join("test/evidence/#{name}.json").read).fetch("steps") ]
  }.freeze
  ACTS = %w[click fill wait_for].freeze
  # The words a selector looks for are no name, and `[open]` or `[type=text]` is the browser's.
  WORDS = /:(?:has-)?text\('([^']*)'\)/
  NAME = /\[data-(?<data>[\w-]+)(?:='?(?<value>[^'\]]*)'?)?\]|#(?<id>[\w-]+)/

  FIELD = /\A#[a-z]+_[a-z]+(:checked)?\z/

  setup do
    # The page with no comment of its own: a name told of in one is not drawn.
    @views = Rails.root.glob("app/views/**/*.erb").to_h { [ it.relative_path_from(Rails.root).to_s, it.read.gsub(/<%#.*?%>/m, "") ] }
    # The folder's own name is the extension's, which `brain3 extensions new` was given.
    @package = File.basename(WALKS.fetch("install-extension").find { it["fill"] == "#extension-source" }["value"])
  end

  test "reads every walk the script takes" do
    assert_equal Rails.root.glob("test/evidence/install-*.json").map { it.basename(".json").to_s }.sort, WALKS.keys.sort
    assert_operator selectors.size, :>=, 25
  end

  test "each thing a walk presses or waits for has its names in one view, together" do
    nowhere = selectors.select { views_of(it).empty? }

    # Rails names a form's field `scope_field`, and no view writes that. Those are the setup's forms, whose files start the jobs.
    assert_empty nowhere - WALKS["install-wizard"].filter_map { it["fill"] || it["wait_for"] }.grep(FIELD),
      "no view has these names together. If they went to a partial, or are written another way, change the walk (#{WALKS.keys.map { "test/evidence/#{it}.json" }.join(", ")}) or this test: the page may be right"
  end

  test "each address a walk goes to is a page's, or the extension's" do
    addresses = WALKS.values.flatten.flat_map { it.values_at("goto", "sign_in") }.compact.map { it.split("?").first }.uniq - [ "/#{@package}" ]

    assert_includes addresses, "/configuracoes/extensoes"
    addresses.each { |address| assert Rails.application.routes.recognize_path(address), address }
  end

  # A sentence of a page is free to change, so a walk waits for no sentence but of the files whose change starts the jobs.
  test "the words a walk looks for are its own, or of a file that starts the jobs" do
    own = WALKS.values.flatten.filter_map { it["value"] }
    code = /\A#{@package.split("_").first.upcase}-\d{4}\z/

    WORKFLOWS.each do |workflow|
      sentences = paths(workflow).grep(%r{\Aconfig/locales/}).flat_map { Rails.root.glob(it) }.map(&:read).join
      strangers = words.reject { own.include?(it) || it.match?(code) || sentences.include?(it) }

      assert_empty strangers, "#{workflow} does not run when these change: wait for a data- attribute instead"
    end
  end

  private
    def selectors = WALKS.values.flatten.flat_map { it.values_at(*ACTS).compact }.uniq.select { names(it).any? }
    def words = WALKS.values.flatten.flat_map { |step| [ step["expect_text"], *step.values_at(*ACTS).compact.flat_map { it.scan(WORDS).flatten } ] }.compact.uniq
    def names(selector) = selector.gsub(WORDS, "").to_enum(:scan, NAME).map { Regexp.last_match.named_captures.symbolize_keys }
    def views_of(selector) = @views.select { |_, view| names(selector).all? { drawn?(view, **it) } }.keys

    # As HTML or as a helper's argument. A command's name is always written out; another attribute's value may be computed, as the count is.
    def drawn?(view, data:, value:, id:)
      return view.match?(/\bid(?:=|: )"#{Regexp.escape(id)}"/) if id

      html, ruby = /\bdata-#{data}(?![\w-])/, /(?<![\w:])(?:#{data.tr("-", "_")}|"(?:data-)?#{data}"): /
      return view.match?(html) || view.match?(/\bdata: \{[^}]*#{ruby}/) unless value
      return true if view.match?(/#{html}="#{Regexp.escape(value)}"/) || view.match?(/#{ruby}"#{Regexp.escape(value)}"/)

      data != "command" && (view.match?(/#{html}="<%=/) || view.match?(/\bdata: \{[^}]*#{ruby}[^"\s]/))
    end

    def paths(workflow)
      doc = YAML.safe_load_file(Rails.root.join(workflow))
      (doc[true] || doc["on"]).values.compact.filter_map { it["paths"] if it.is_a?(Hash) }.flatten
    end
end

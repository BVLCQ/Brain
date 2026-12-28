require "test_helper"

# One definition, on the server (E-15, L-06): the browser's form code asks the server what a date or a duration means and
# never reads one itself, and no form field is described in JavaScript or in a view by hand.
class FormsServerSideTest < ActiveSupport::TestCase
  JS = Rails.root.glob("app/javascript/**/*.js")
  LOCALE = :"pt-BR"

  test "reads no date and no duration in JavaScript" do
    found = JS.flat_map do |path|
      path.read.lines.each_with_index.filter_map do |line, number|
        "#{path.relative_path_from(Rails.root)}:#{number + 1}: #{line.strip}" if line.match?(/Date\.parse|new Date\(|Intl\.DateTimeFormat|toLocale(?:Date|Time)String|(?:from|import) +["'](?:chrono|dayjs|moment|date-fns)/)
      end
    end

    assert_empty found, "a date is read by the server (Form::Preview): the browser only asks"
  end

  test "keeps the form's browser code to asking and showing: its one request is the preview's" do
    form = Rails.root.join("app/javascript/controllers/form_controller.js").read

    assert_equal [ "this.previewUrlValue" ], form.scan(/fetch\(`?\$?\{?(this\.\w+)/).flatten
  end

  test "draws every field of a form from the command's declared params, never by hand" do
    views = Rails.root.glob("app/views/**/*.erb").reject { it.to_s.include?("app/views/forms/") }
    by_hand = views.select { it.read.match?(/form_with[^%]*data:[^%]*controller: "form"/) && !it.read.include?(%(render "forms/field", form:, field:)) }

    assert_empty by_hand.map { it.relative_path_from(Rails.root).to_s }, "a form is drawn from Form::Definition: forms/_dialog, and a package's on its page"
  end

  # The words of every form's dialog, its title and its submit, are in the locale (`forms.<command>.title|submit`, and
  # `…only.<field>.…` for a form narrowed to one field). A form comes back after a refusal the model itself makes
  # (`Form::Definition#refused`), which no GET needs to have shown first (a post from a stale page), so visiting the
  # page cannot vouch for these two words: a missing one reaches the owner as a raw key (pitfall 9, #322). The registry
  # knows an extension's forms, on or off; the Core's are the commands whose controller can draw a refused form
  # (`refused_form`), not the words themselves, which is what this test holds (PR #38's re-review).
  test "words the title and the submit of every command's form in pt-BR, of a narrowed one's too" do
    core = Brain::Commands::Catalog.entries.map(&:declaration).select do |declaration|
      controller = "#{declaration.controller_path.camelize}Controller".constantize
      controller.method_defined?(:refused_form) || controller.private_method_defined?(:refused_form)
    end
    forms = ExtensionCommand.all.select(&:form?).map(&:declaration) + core
    missing = forms.flat_map do |declaration|
      %w[ title submit ].reject { |word| I18n.exists?("forms.#{declaration.name}.#{word}", LOCALE) }.map { |word| "forms.#{declaration.name}.#{word}" }
    end
    # A narrowed form's two words are their own keys, held the same way.
    words = I18n.t("forms", locale: LOCALE)
    narrowed = words.flat_map do |area, commands|
      commands.is_a?(Hash) ? commands.filter_map { |verb, words| [ "#{area}.#{verb}", words[:only] ] if words.is_a?(Hash) && words[:only].is_a?(Hash) } : []
    end
    missing += narrowed.flat_map do |name, only|
      only.keys.flat_map { |field| %w[ title submit ].reject { |word| I18n.exists?("forms.#{name}.only.#{field}.#{word}", LOCALE) }.map { |word| "forms.#{name}.only.#{field}.#{word}" } }
    end

    assert_not_empty forms
    assert_empty missing, "a form's words pt-BR lacks: a refused post would show the raw key"
  end

  test "has the provenance params of the catalog equal to the events' provenances, none a field of a form" do
    assert_equal Event::PROVENANCES, Brain::Commands::Declaration::PROVENANCE.dig(:prov, :enum)
    assert Brain::Commands::Declaration::PROVENANCE.values.all? { it[:input] == :none }
  end
end

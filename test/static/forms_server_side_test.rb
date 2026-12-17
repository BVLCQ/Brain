require "test_helper"

# One definition, on the server (E-15, L-06): the browser's form code asks the server what a date or a duration means and
# never reads one itself, and no form field is described in JavaScript or in a view by hand.
class FormsServerSideTest < ActiveSupport::TestCase
  JS = Rails.root.glob("app/javascript/**/*.js")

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
    by_hand = views.select { it.read.match?(/form_with[^%]*data:[^%]*controller: "form"/) }

    assert_empty by_hand.map { it.relative_path_from(Rails.root).to_s }, "forms/_dialog is the one form: it is drawn from Form::Definition"
  end

  test "has the provenance params of the catalog equal to the events' provenances, none a field of a form" do
    assert_equal Event::PROVENANCES, Brain::Commands::Declaration::PROVENANCE.dig(:prov, :enum)
    assert Brain::Commands::Declaration::PROVENANCE.values.all? { it[:input] == :none }
  end
end

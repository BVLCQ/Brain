require "test_helper"

# Every line the owner approves is a Gate::Line (#72), which alone knows how to set apart what somebody else wrote. The
# dialog refuses anything else as it opens; this keeps the ways around it out of the code.
class GateLinesTest < ActiveSupport::TestCase
  METHODS = /^\s+def (?:gate_preview|gate_plan|gate_lines|gate_warning|batch_preview|left_out|left_out_lines|lines|line|plan)\b.*?^\s+end$/m
  # Text of the app's own, with no value in it: the styleguide's samples, and the commands a grant names as examples.
  RAW = %w[ app/models/gate/line.rb app/controllers/styleguides_controller.rb app/models/question/grant.rb ].freeze

  test "makes no line of a gate from a bare text" do
    offences = files.flat_map { |path| offences_in(path).map { "#{path}: #{it}" } }

    assert_empty offences, "make the line with Gate::Line.say (an extension, with Brain::Extensions.line):\n#{offences.join("\n")}"
  end

  test "builds a line's pieces by hand nowhere" do
    raw = files.select { Rails.root.join(it).read.match?(/Gate::Line\.new|Gate::Line::Value/) }

    assert_empty raw - RAW, "give the words to Gate::Line.say, so a value never passes for one of them"
  end

  # Why two tasks look the same (Task::Similarity's words), why an export cannot go to Drive now (its refusals' words), and the
  # options Brain gives a denied permission.
  OURS = %w[ app/models/duplicate_pair.rb app/models/export/drive.rb app/models/gate/line.rb app/models/question.rb ].freeze

  test "says of a text put together elsewhere that it is Brain's in few places" do
    assert_equal OURS, files.select { Rails.root.join(it).read.match?(/Gate::Line\.ours|self\.ours/) }.sort
  end

  test "refuses a dialog, and an extension's plan, whose lines are bare texts" do
    declaration = Brain::Commands::Catalog.find("questions.drop").declaration
    gate = Gate.new(declaration, payload: {}, destination: "POST /x")

    assert_raises(ArgumentError) { Gate::Dialog.new(gate, ticket: "", params: {}, scope: nil, url: "/", method: "POST", back: "/", preview: [ "TASK-0901 sai" ]) }
  end

  test "sees the ways a bare text gets in" do
    [ %(t("a.b", title:)), %(I18n.t("a", title:)), %("\#{code} · \#{title}"), %(t("a.b", code: Gate::Line.id(code), title:)) ].each do |text|
      assert_equal 1, bare("    def gate_preview\n      [ #{text} ]\n    end\n").size, text
    end
    assert_empty bare(%(    def gate_preview\n      [ Gate::Line.say("a.b", title: @task.title) ]\n    end\n))
  end

  private
    def files
      Dir.chdir(Rails.root) { Dir["{app/controllers,app/models,extensions/*/app}/**/*.rb"] }
    end

    # In a controller's gate methods, and in any class whose lines are a gate's.
    def offences_in(path)
      text = Rails.root.join(path).read
      path.start_with?("app/controllers") || text.match?(/Gate::Line|Brain::Extensions\.line/) ? bare(text) : []
    end

    # A translation called bare on any line of them, or a text put together there by hand.
    def bare(text)
      text.scan(METHODS).flat_map do |body|
        body.lines.reject { it.match?(/^\s*(?:#|raise )/) }.select do |line|
          line.gsub(/Gate::Line\.id\((?:I18n\.)?t\(/, "").match?(/(?<![\w.])(?:I18n\.)?t\(/) || (line.match?(/"[^"]*#\{[^"]*" ?[\],]/) && !line.match?(/Gate::Line\.|line\("/))
        end.map(&:strip)
      end
    end
end

require "test_helper"

# Agent text is untrusted (M-06, U13): Rails escapes everything a view prints, and only a short allow-list may mark a
# string as safe HTML. `raw`, `html_safe` and `<%==` anywhere else fail here (docs/engineering/testing.md §5).
class HtmlSafeTest < ActiveSupport::TestCase
  FILES = %w[
    app/**/*.rb
    app/**/*.erb
    app/**/*.jbuilder
    lib/**/*.rb
    extensions/*/app/**/*.rb
    extensions/*/app/**/*.erb
    extensions/*/lib/**/*.rb
  ].freeze

  # Each entry names its file and why the string it marks safe can never carry untrusted text.
  ALLOWED = {
    "app/helpers/icons_helper.rb" => "the vendored Heroicons, read from app/assets/images/icons/ and never from input",
    "app/models/export/page.rb" => "an export's inline parts: Brain's own compiled stylesheet and script, and JSON through json_escape"
  }.freeze

  HTML_SAFE = /\.html_safe\b/
  DOUBLE_EQUALS = /<%==/
  # A call to the `raw` helper, not a local variable named raw (`raw = …`, `raw ? … : …`).
  RAW_CALL = /(?<![\w.:@])raw(?:\(|[ \t]+(?![=?:|&]))/

  test "marks HTML safe only in the allow-list" do
    offences = scanned_files.flat_map do |path|
      unsafe_lines(path).map { |line, text| "#{relative(path)}:#{line}: #{text.strip}" }
    end.reject { ALLOWED.key?(it.split(":").first) }

    assert_empty offences, "raw, html_safe or <%== outside the allow-list (M-06; test/static/html_safe_test.rb)"
  end

  test "lists only files that still mark HTML safe" do
    stale = ALLOWED.keys.reject { |path| unsafe_lines(Rails.root.join(path)).any? }

    assert_empty stale, "allow-list entries with nothing left to allow"
  end

  test "catches each way of marking HTML safe" do
    [ "<%= raw @brief %>", "<%= raw(@brief) %>", "<%== @brief %>", "@brief.html_safe", "tag.p(note.html_safe)" ].each do |sample|
      assert unsafe?(sample), "missed #{sample}"
    end
  end

  test "lets escaped output and raw-named variables through" do
    [ "raw = collect_body(response_body)", "raw ? verify(raw) : nil", "<%= @brief %>", "# Brain 2's `raw archive`",
      "sanitize_raw(input)", "params[:raw]" ].each do |sample|
      assert_not unsafe?(sample), "flagged #{sample}"
    end
  end

  private
    def scanned_files
      FILES.flat_map { Dir[Rails.root.join(it)] }.map { Pathname(it) }.uniq
    end

    def unsafe_lines(path)
      path.each_line.with_index(1).select { |text, _| unsafe?(text) }.map { |text, line| [ line, text ] }
    end

    def unsafe?(text)
      code = text.sub(/\A\s*#.*/, "").sub(/<%#.*/, "")
      [ HTML_SAFE, DOUBLE_EQUALS, RAW_CALL ].any? { code.match?(it) }
    end

    def relative(path)
      Pathname(path).relative_path_from(Rails.root).to_s
    end
end

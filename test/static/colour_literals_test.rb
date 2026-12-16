require "test_helper"

# Tokens only (docs/design/ui-style.md §1.2, E-14): a raw colour value lives in app/assets/tailwind/themes.css and
# nowhere else in the UI. Markup and CSS name colours through daisyUI's semantic utilities and Brain's tokens.
class ColourLiteralsTest < ActiveSupport::TestCase
  THEMES = Rails.root.join("app/assets/tailwind/themes.css")

  UI_FILES = %w[
    app/views/**/*.erb
    app/helpers/**/*.rb
    app/javascript/**/*.js
    app/assets/tailwind/**/*.css
    app/assets/stylesheets/**/*.css
    app/assets/images/**/*.svg
    extensions/*/app/views/**/*.erb
    extensions/*/app/helpers/**/*.rb
    extensions/*/app/javascript/**/*.js
    extensions/*/app/assets/**/*.css
  ].freeze

  HEX = /(?<![\w&#])#(?:\h{8}|\h{6}|\h{3,4})(?![\w-])/
  FUNCTION = /\b(?:rgba?|hsla?|hwb|oklch|oklab|lab|lch|color)\(/i
  # Tailwind's own palette (bg-red-500, text-white) bypasses the themes as surely as a hex value does.
  PALETTE = /(?<![\w-])(?:[\w-]+:)*(?:bg|text|border|ring|outline|fill|stroke|from|via|to|divide|decoration|accent|caret|shadow|placeholder)-(?:(?:slate|gray|zinc|neutral|stone|red|orange|amber|yellow|lime|green|emerald|teal|cyan|sky|blue|indigo|violet|purple|fuchsia|pink|rose)-\d{2,3}|white|black)(?![\w-])/
  NAMED = /:\s*(?:white|black|red|green|blue|yellow|orange|purple|pink|gray|grey)\s*[;}]/i

  test "keeps every colour literal inside themes.css" do
    offences = ui_files.flat_map do |path|
      literals_in(path).map { |line, literal| "#{relative(path)}:#{line}: #{literal}" }
    end

    assert_empty offences, "colour literals outside app/assets/tailwind/themes.css (ui-style.md §1.2)"
  end

  test "scans the design system's own files" do
    scanned = ui_files.map { relative(it) }

    %w[app/assets/tailwind/application.css app/assets/tailwind/tokens.css app/assets/tailwind/brain.css].each do |path|
      assert_includes scanned, path
    end
    assert_not_includes scanned, "app/assets/tailwind/themes.css"
  end

  test "catches each kind of colour literal" do
    [ 'class="bg-[#3b5bdb]"', "color: #fff;", "fill: rgb(0 0 0)", "color: oklch(70% 0.1 250)",
      "border-color: hsl(0 0% 0%)", 'class="text-white"', 'class="hover:bg-red-500"', "color: black;" ].each do |sample|
      assert literals_in_text(sample).any?, "missed #{sample}"
    end
  end

  test "lets ids, anchors, tokens and references through" do
    [ 'href="#botoes"', 'id="cadd"', "TASK-0146 · #expansao", "bg-base-200 text-base-content badge-neutral",
      "color: var(--color-primary);", "background: color-mix(in oklab, var(--color-primary) 10%, transparent);",
      '#{task.code}', "&#8592;" ].each do |sample|
      assert_empty literals_in_text(sample), "flagged #{sample}"
    end
  end

  test "keeps raw colours in themes.css inside the theme blocks" do
    outside = THEMES.read.gsub(%r{/\*.*?\*/}m, "").gsub(/@plugin\s+"[^"]+"\s*\{[^}]*\}/m, "")

    assert_empty literals_in_text(outside)
  end

  private
    def ui_files
      UI_FILES.flat_map { Dir[Rails.root.join(it)] }.map { Pathname(it) }.reject { it == THEMES }.uniq
    end

    def literals_in(path)
      path.each_line.with_index(1).flat_map do |text, line|
        literals_in_text(text).map { [ line, it ] }
      end
    end

    def literals_in_text(text)
      text = text.gsub(/color-mix\(/i, "mix(")
      [ HEX, FUNCTION, PALETTE, NAMED ].flat_map { text.scan(it) }.map { Array(it).first || it }
    end

    def relative(path)
      Pathname(path).relative_path_from(Rails.root).to_s
    end
end

require "test_helper"

# The closed type scale (docs/design/ui-style.md §3, E-14): seven sizes, declared in tokens.css, and no other size in
# markup, helpers, Stimulus controllers or Brain's CSS.
class TypeScaleTest < ActiveSupport::TestCase
  TOKENS = Rails.root.join("app/assets/tailwind/tokens.css")
  SCALE_PX = { "2xs" => 10.5, "xs" => 11.5, "sm" => 12.5, "base" => 14, "lg" => 16, "xl" => 20, "2xl" => 26 }.freeze

  MARKUP = %w[
    app/views/**/*.erb
    app/helpers/**/*.rb
    app/javascript/**/*.js
    extensions/*/app/views/**/*.erb
    extensions/*/app/helpers/**/*.rb
    extensions/*/app/javascript/**/*.js
  ].freeze
  STYLES = %w[app/assets/tailwind/**/*.css app/assets/stylesheets/**/*.css extensions/*/app/assets/**/*.css].freeze

  SIZE_UTILITY = /(?<![\w-])(?:[\w-]+:)*text-(\d*x[sl]|sm|base|lg)(?:\/[\w.\[\]-]+)?(?![\w-])/
  ARBITRARY = /(?<![\w-])(?:[\w-]+:)*text-[\[(]/
  INLINE_SIZE = /font-size\s*:/

  test "declares exactly the seven sizes in tokens.css, after resetting Tailwind's" do
    css = TOKENS.read

    assert_match(/--text-\*:\s*initial;/, css)
    declared = css.scan(/--text-([\w-]+):\s*([\d.]+)rem;/).to_h { |name, rem| [ name, rem.to_f * 16 ] }
    assert_equal SCALE_PX, declared
  end

  test "uses only the seven sizes in markup, helpers, controllers and @apply" do
    offences = files(MARKUP + STYLES).flat_map do |path|
      offences_in(path) do |text|
        text.scan(SIZE_UTILITY).flatten.reject { SCALE_PX.key?(it) }.map { "text-#{it}" } + text.scan(ARBITRARY)
      end
    end

    assert_empty offences, "sizes outside the closed scale (ui-style.md §3)"
  end

  test "sets font sizes in Brain's CSS only through the scale's tokens" do
    offences = files(STYLES).reject { it == TOKENS }.flat_map do |path|
      offences_in(path) { |text| text.match?(INLINE_SIZE) && !text.match?(/font-size\s*:\s*var\(--text-/) ? [ text.strip ] : [] }
    end

    assert_empty offences
  end

  test "catches sizes outside the scale" do
    [ 'class="text-3xl"', 'class="md:text-[13px]"', 'class="text-(length:--x)"', 'class="lg:text-9xl"' ].each do |sample|
      flagged = sample.scan(SIZE_UTILITY).flatten.reject { SCALE_PX.key?(it) } + sample.scan(ARBITRARY)
      assert flagged.any?, "missed #{sample}"
    end
  end

  test "lets the scale, colours and alignment through" do
    [ 'class="text-2xs text-muted"', 'class="text-sm/6 md:text-base"', 'class="text-xl text-center text-primary"',
      'class="text-2xl text-base-content text-error-content"' ].each do |sample|
      flagged = sample.scan(SIZE_UTILITY).flatten.reject { SCALE_PX.key?(it) } + sample.scan(ARBITRARY)
      assert_empty flagged, "flagged #{sample}"
    end
  end

  private
    def files(globs)
      globs.flat_map { Dir[Rails.root.join(it)] }.map { Pathname(it) }.uniq
    end

    def offences_in(path)
      path.each_line.with_index(1).flat_map do |text, line|
        yield(text).map { "#{path.relative_path_from(Rails.root)}:#{line}: #{it}" }
      end
    end
end

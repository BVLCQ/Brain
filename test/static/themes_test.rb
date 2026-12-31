require "test_helper"

# Brain 2's tokens win (U1, E-14): themes.css carries the values docs/design/ui-style.md §2 copied from Brain 2's
# dashboard.css, in the two daisyUI themes, and every text-on-fill pair meets WCAG 2.2 AA in both (E-19).
class ThemesTest < ActiveSupport::TestCase
  THEMES = Rails.root.join("app/assets/tailwind/themes.css")
  UI_STYLE = Rails.root.join("docs/design/ui-style.md")
  FILLS = %w[primary secondary accent neutral info success warning error].freeze

  setup do
    @themes = THEMES.read.scan(/@plugin\s+"[^"]*daisyui-theme\.mjs"\s*\{([^}]*)\}/m).to_h do |(body)|
      properties = body.scan(/([\w-]+):\s*([^;]+);/).to_h { |name, value| [ name, value.strip.delete('"') ] }
      [ properties.fetch("name"), properties ]
    end
  end

  test "declares the light theme as the default and the dark one for a dark system" do
    assert_equal %w[brain brain-dark], @themes.keys
    assert_equal "true", @themes["brain"]["default"]
    assert_equal "light", @themes["brain"]["color-scheme"]
    assert_equal "true", @themes["brain-dark"]["prefersdark"]
    assert_equal "dark", @themes["brain-dark"]["color-scheme"]
  end

  test "carries Brain 2's daisyUI colours as ui-style.md lists them" do
    table = UI_STYLE.read.scan(/^\| `--[\w-]+` \| [^|]+ \| `(--color-[\w-]+)`[^|]*\| `(#\h{6})` \| `(#\h{6})` \|$/)

    assert_operator table.size, :>=, 11
    table.each do |variable, light, dark|
      assert_equal light, @themes["brain"][variable], "brain #{variable}"
      assert_equal dark, @themes["brain-dark"][variable], "brain-dark #{variable}"
    end
  end

  test "carries Brain 2's custom tokens as ui-style.md lists them" do
    table = UI_STYLE.read.scan(/^\| `--color-([\w-]+)`(?: \/ `--color-([\w-]+)`)? \| [^|]+ \| `([^`]+)`(?: \/ `([^`]+)`)? \| `([^`]+)`(?: \/ `([^`]+)`)? \|/)

    assert_operator table.size, :>=, 6
    table.each do |name, second, light, light_second, dark, dark_second|
      { name => [ light, dark ], second => [ light_second, dark_second ] }.except(nil).each do |token, (light_value, dark_value)|
        assert_equal light_value, @themes["brain"]["--brain-#{token}"], "brain --brain-#{token}"
        assert_equal dark_value, @themes["brain-dark"]["--brain-#{token}"], "brain-dark --brain-#{token}"
      end
    end
  end

  test "aliases secondary and accent to primary" do
    @themes.each_value do |theme|
      %w[secondary accent].each do |alias_name|
        assert_equal theme["--color-primary"], theme["--color-#{alias_name}"]
        assert_equal theme["--color-primary-content"], theme["--color-#{alias_name}-content"]
      end
    end
  end

  test "meets AA (4.5:1) for text on every fill and on both bases, in both themes" do
    @themes.each do |name, theme|
      FILLS.each do |fill|
        ratio = contrast(theme.fetch("--color-#{fill}-content"), theme.fetch("--color-#{fill}"))
        assert_operator ratio, :>=, 4.5, "#{name}: #{fill}-content on #{fill} is #{ratio.round(2)}:1"
      end

      %w[--color-base-content --brain-muted --color-primary --brain-sug-date --brain-sug-score].each do |text|
        %w[--color-base-100 --color-base-200].each do |base|
          ratio = contrast(theme.fetch(text), theme.fetch(base))
          assert_operator ratio, :>=, 4.5, "#{name}: #{text} on #{base} is #{ratio.round(2)}:1"
        end
      end
    end
  end

  test "draws the edge of a field at 3:1 (WCAG 1.4.11) on every surface one may sit on, in both themes" do
    @themes.each do |name, theme|
      %w[--color-base-100 --color-base-200 --color-base-300 --color-neutral].product(%w[--brain-field-edge --brain-muted]).each do |surface, edge|
        ratio = contrast(theme.fetch(edge), theme.fetch(surface))
        assert_operator ratio, :>=, 3, "#{name}: #{edge} on #{surface} is #{ratio.round(2)}:1"
      end
    end
  end

  private
    def contrast(foreground, background)
      lighter, darker = [ luminance(foreground), luminance(background) ].sort.reverse
      (lighter + 0.05) / (darker + 0.05)
    end

    def luminance(hex)
      red, green, blue = hex.delete_prefix("#").scan(/\h\h/).map { channel(it.to_i(16) / 255.0) }
      0.2126 * red + 0.7152 * green + 0.0722 * blue
    end

    def channel(value)
      value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055)**2.4
    end
end
